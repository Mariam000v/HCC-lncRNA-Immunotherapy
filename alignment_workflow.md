# RNA-seq alignment with STAR

[Study overview](README.md) · [Original mapping script](scripts/Mapping.sh) · [Original retry script](scripts/redo_mapping.sh)

This workflow documents my contribution to the HCC immunotherapy project. I aligned trimmed paired-end RNA-seq reads to the human reference genome (hg38) using STAR and GENCODE v49. The output was a coordinate-sorted BAM file for each sample, ready for gene-level counting after quality review.

The two Bash scripts preserve the original analysis. This guide adds input checks and a safer recovery procedure that keeps previous outputs and logs intact.

## 1. Prepare the working directory

The original scripts expect the repository at `~/proj_lncRNA_immuno`. Run the blocks in order in **one Bash session**. Each block uses a subshell so a failed check stops that block. Resolve any errors before continuing.

You need STAR, gzip, zcat and samtools. Supply the hg38 FASTA and the matching, uncompressed [GENCODE v49 annotation](https://ftp.ebi.ac.uk/pub/databases/gencode/Gencode_human/release_49/gencode.v49.chr_patch_hapl_scaff.annotation.gtf.gz). Verify that chromosome names and reference sequences match, including any scaffold or alternate sequences used in the annotation. The reference files and reads are external to this repository.

```bash
project="$HOME/proj_lncRNA_immuno"
ref="$project/refdata/hg38"
index="$ref/STAR_index"
gtf="$ref/gencode.v49.chr_patch_hapl_scaff.annotation.gtf"
reads="$project/data/trimmed_reads"
mapping="$project/data/mapping"
logs="$project/results/star_logs"

(
  set -eu
  for tool in STAR gzip zcat samtools; do command -v "$tool"; done
  test -s "$project/scripts/Mapping.sh"
  test -s "$ref/hg38.fasta"
  test -s "$gtf"
  mkdir -p "$mapping" "$logs"
)
```

## 2. Check the read pairs

Each sample needs two compressed FASTQ files, for example `S01_1_trimmed.fastq.gz` and `S01_2_trimmed.fastq.gz`. Use simple sample IDs containing letters, digits, dots, underscores or hyphens. The original script assumes paths without spaces.

```bash
(
  set -eu
  shopt -s nullglob
  pairs=("$reads"/*_1_trimmed.fastq.gz)
  (( ${#pairs[@]} > 0 )) || { echo "No read pairs found"; exit 1; }
  for r1 in "${pairs[@]}"; do
    id=${r1##*/}
    id=${id%_1_trimmed.fastq.gz}
    [[ $id =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { echo "Check ID: $id"; exit 1; }
    r2="$reads/${id}_2_trimmed.fastq.gz"
    [[ -s $r1 && -s $r2 ]] || { echo "Missing or empty mate: $id"; exit 1; }
    gzip -t "$r1" "$r2"
  done
  echo "Read pairs checked: ${#pairs[@]}"
)
```

## 3. Build the STAR index once

Skip this step if you already have a compatible index built from the same reference and annotation. The command stops if the index directory already exists.

```bash
(
  set -eu
  mkdir "$index"
  cd "$index"
  STAR --runThreadN 8 \
    --runMode genomeGenerate \
    --genomeDir "$index" \
    --genomeFastaFiles "$ref/hg38.fasta" \
    --sjdbGTFfile "$gtf"
)
```

## 4. Align the samples

[Mapping.sh](scripts/Mapping.sh) runs up to two STAR jobs at once with eight threads each. Check that the machine can accommodate both jobs and the human genome index. The following guard prevents a fresh batch from overwriting previous results.

```bash
(
  set -eu
  cd "$project"
  if [[ -n $(find "$mapping" "$logs" -mindepth 1 -print -quit) ]]; then
    echo "Existing outputs found. Inspect them in step 5 before rerunning."
    exit 1
  fi
  bash scripts/Mapping.sh
)
```

## 5. Check every expected output

The batch script prints a success message even when a background job fails. Start from the input sample IDs so missing BAMs are detected alongside empty or incomplete files. The check below writes a new report for each run.

```bash
(
  set -eu
  command -v samtools >/dev/null
  shopt -s nullglob
  pairs=("$reads"/*_1_trimmed.fastq.gz)
  (( ${#pairs[@]} > 0 )) || { echo "No input samples found"; exit 1; }
  report=$(mktemp "$project/results/failed_samples.XXXXXX")
  for r1 in "${pairs[@]}"; do
    id=${r1##*/}
    id=${id%_1_trimmed.fastq.gz}
    bam="$mapping/${id}_Aligned.sortedByCoord.out.bam"
    if [[ ! -s $bam ]] || ! samtools quickcheck -v "$bam"; then
      printf '%s\n' "$id" >> "$report"
    fi
  done
  echo "Samples requiring review: $(wc -l < "$report")"
  echo "Report: $report"
  cat "$report"
)
```

| Output | What to check |
| --- | --- |
| `data/mapping/<ID>_Aligned.sortedByCoord.out.bam` | File presence and basic integrity. `quickcheck` checks the header and end of file, without scanning every record. |
| `data/mapping/<ID>_Log.final.out` | Input read count, uniquely mapped reads, multimapping and reasons for unmapped reads. Compare across samples to spot outliers. |
| `results/star_logs/<ID>_STAR.log` | Errors or warnings captured from each alignment job. |

## 6. Retry one sample without deleting previous results

Inspect the logs and fix the cause of failure first. The archived [redo_mapping.sh](scripts/redo_mapping.sh) can delete logs and partial outputs, skip empty BAMs and exit after the first counter increment. Use the isolated retry below instead. Replace `S01` with one ID from the report.

```bash
(
  set -eu
  id="S01"
  [[ $id =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || exit 1
  r1="$reads/${id}_1_trimmed.fastq.gz"
  r2="$reads/${id}_2_trimmed.fastq.gz"
  [[ -s $r1 && -s $r2 ]] || { echo "Check both mates for $id"; exit 1; }
  retry=$(mktemp -d "$project/results/retry.${id}.XXXXXX")
  echo "Retry directory: $retry"
  STAR --runThreadN 4 \
    --genomeDir "$index" \
    --readFilesIn "$r1" "$r2" \
    --readFilesCommand zcat \
    --outFileNamePrefix "$retry/${id}_" \
    --outSAMtype BAM SortedByCoordinate \
    --outSAMattributes All > "$retry/${id}_STAR.log" 2>&1
  samtools quickcheck -v "$retry/${id}_Aligned.sortedByCoord.out.bam"
  cat "$retry/${id}_Log.final.out"
)
```

Review the retry metrics before selecting the BAM for counting. The retry directory is separate, so step 5 will continue to report the original failure. Record the accepted BAM path for each sample and include each sample only once in the count matrix.
