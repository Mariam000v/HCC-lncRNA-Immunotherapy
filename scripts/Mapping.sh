#!/usr/bin/env bash
# Align trimmed paired-end reads with STAR. Run from any working directory.
set -euo pipefail
shopt -s nullglob

root=${PROJECT_DIR:-"$HOME/proj_lncRNA_immuno"}
reads="$root/data/trimmed_reads"
index="$root/refdata/hg38/STAR_index"
out="$root/data/mapping"
logs="$root/results/star_logs"
threads=${THREADS:-8}
jobs=${PARALLEL_JOBS:-2}

die() { echo "$*" >&2; exit 1; }
for tool in STAR zcat samtools; do
    command -v "$tool" >/dev/null || die "Missing dependency: $tool"
done
[[ $threads =~ ^[1-9][0-9]*$ && $jobs =~ ^[1-9][0-9]*$ ]] ||
    die "THREADS and PARALLEL_JOBS must be positive integers"
for file in Genome SA SAindex genomeParameters.txt; do
    [[ -s "$index/$file" ]] || die "Missing STAR index file: $file"
done

# Validate the whole batch before launching any jobs.
mkdir -p "$out" "$logs"
first=("$reads"/*_1_trimmed.fastq.gz)
second=("$reads"/*_2_trimmed.fastq.gz)
(( ${#first[@]} > 0 )) || die "No read pairs found in $reads"
(( ${#first[@]} == ${#second[@]} )) || die "Unequal numbers of mate files"
samples=()
for r1 in "${first[@]}"; do
    name=${r1##*/}
    id=${name%_1_trimmed.fastq.gz}
    [[ $id =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "Unsupported sample ID: $id"
    r2="$reads/${id}_2_trimmed.fastq.gz"
    [[ -s $r1 && -r $r1 && -s $r2 && -r $r2 ]] || die "Check both reads for $id"
    samples+=("$id")
done
existing=("$out"/* "$logs"/*)
(( ${#existing[@]} == 0 )) || die "Use empty mapping and log directories to protect existing results"

align_sample() {
    local id=$1
    local prefix="$out/${id}_"
    STAR --runThreadN "$threads" \
         --genomeDir "$index" \
         --readFilesIn "$reads/${id}_1_trimmed.fastq.gz" "$reads/${id}_2_trimmed.fastq.gz" \
         --readFilesCommand zcat \
         --outFileNamePrefix "$prefix" \
         --outSAMtype BAM SortedByCoordinate \
         --outSAMattributes All || return 1
    [[ -s "${prefix}Log.final.out" ]] || return 1
    samtools quickcheck -v "${prefix}Aligned.sortedByCoord.out.bam"
}

# Wait for each process separately so one failed alignment cannot go unnoticed.
pids=()
batch=()
failed=0
wait_for_batch() {
    local i
    for i in "${!pids[@]}"; do
        if wait "${pids[i]}"; then
            echo "Completed: ${batch[i]}"
        else
            echo "Check $logs/${batch[i]}_STAR.log and STAR outputs" >&2
            failed=1
        fi
    done
    pids=()
    batch=()
    if (( failed )); then die "Batch incomplete. Review logs before continuing."; fi
}

for id in "${samples[@]}"; do
    align_sample "$id" > "$logs/${id}_STAR.log" 2>&1 &
    pids+=("$!")
    batch+=("$id")
    if (( ${#pids[@]} >= jobs )); then wait_for_batch; fi
done
if (( ${#pids[@]} )); then wait_for_batch; fi
echo "Completed ${#samples[@]} alignments. Review STAR mapping metrics before counting."
