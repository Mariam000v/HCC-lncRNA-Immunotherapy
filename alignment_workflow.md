# RNA-seq alignment for the HCC immunotherapy study

[Study overview](README.md) · [Mapping script](scripts/Mapping.sh) · [Quality control](#quality-control) · [Troubleshooting](#troubleshooting)

**How did we go from tumor RNA sequencing reads to gene expression measurements?** My part of the study was to align paired-end reads to the human genome. The team then used featureCounts to quantify reads assigned to genes, including long non-coding RNA genes, across 69 tumor samples.

I used Bash to pair the input files by sample ID, run STAR in parallel and save a separate alignment log for each sample. Keeping the same ID in the FASTQ, BAM and log filenames made it possible to trace an alignment back to its input reads.

| Stage | Method | Output |
| --- | --- | --- |
| Reference preparation | Build a STAR index using hg38 and GENCODE v49 gene annotations | Indexed genome with annotated splice junctions |
| Alignment | Map trimmed paired-end reads with STAR, two samples at a time | Coordinate-sorted BAM files |
| Quality review | Compare the expected samples with the alignment outputs and review STAR metrics | Sample-level evidence for selecting BAMs for counting |

## Quality control

A BAM file can be intact even when relatively few reads map uniquely. File integrity and mapping quality therefore answer different questions.

| Output | What to check |
| --- | --- |
| `data/mapping/<ID>_Aligned.sortedByCoord.out.bam` | File presence and basic integrity. `quickcheck` checks the header and end of file, without scanning every record. |
| `data/mapping/<ID>_Log.final.out` | Input read count, uniquely mapped reads, multimapping and reasons for unmapped reads. Compare across samples to spot outliers. |
| `results/star_logs/<ID>_STAR.log` | Errors or warnings captured from each alignment job. |

For example, if one sample has a much lower uniquely mapped fraction than the rest of the cohort, compare its multimapping and unmapped read categories with the other samples before deciding whether to realign it.

## Reproducing the alignment

The [original Bash scripts](scripts/) document the study implementation. This guide adds pre-run checks, a samtools integrity check and an isolated retry procedure. These additions are for reuse and are separate from the methods reported in the [preprint](preprint.pdf).

### 1. Prepare the working directory

The original scripts expect the repository at `~/proj_lncRNA_immuno`. Run the blocks in order in **one Bash session**. Each block uses a subshell so a failed check stops that block. Resolve any errors before continuing.

You need STAR, gzip, zcat and samtools. Supply the hg38 FASTA and the matching, uncompressed [GENCODE v49 annotation](https://ftp.ebi.ac.uk/pub/databases/gencode/Gencode_human/release_49/gencode.v49.chr_patch_hapl_scaff.annotation.gtf.gz). Verify that chromosome names and reference sequences match, including any scaffold or alternate sequences used in the annotation. The reference files and reads are external to this repository.

<details>
<summary>Set paths and check dependencies</summary>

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

</details>

### 2. Check the read pairs

Each sample needs two compressed FASTQ files, for example `S01_1_trimmed.fastq.gz` and `S01_2_trimmed.fastq.gz`. Use simple sample IDs containing letters, digits, dots, underscores or hyphens. The original script assumes paths without spaces.

<details>
<summary>Verify paired FASTQ files</summary>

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

</details>

### 3. Build the STAR index once

Skip this step if you already have a compatible index built from the same reference and annotation. The command stops if the index directory already exists.

<details>
<summary>Generate the STAR index</summary>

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

</details>

### 4. Align the samples

[Mapping.sh](scripts/Mapping.sh) runs up to two STAR jobs at once with eight threads each. Check that the machine can accommodate both jobs and the human genome index. The following guard prevents a fresh batch from overwriting previous results.

<details>
<summary>Run the alignment batch</summary>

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

</details>

### 5. Check every expected output

Use the input sample IDs as a checklist. The batch completion message alone cannot confirm individual job outcomes. This check records missing, empty or incomplete BAMs in a separate report for each run. Review the [STAR metrics](#quality-control) even when the report is empty.

<details>
<summary>Check BAM integrity with samtools</summary>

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

</details>

## Troubleshooting

Use these checks if an output needs review. They describe possible situations when reusing the workflow.

| Observation | First check |
| --- | --- |
| No read pairs detected | Compare the filenames with the expected suffixes in step 2 and check the input directory. |
| STAR cannot load the index | Confirm that the index path, STAR version and reference files match the index build. |
| A BAM is missing or incomplete | Read the sample’s STAR log and check available disk space and memory before retrying. |
| Only one sample needs another run | Use the isolated retry below to preserve earlier outputs and logs. |

> **Before rerunning:** The archived [retry script](scripts/redo_mapping.sh) can remove partial outputs and logs, skip zero-byte BAMs and stop at its first counter increment. Use the procedure below for a new run.

<details>
<summary>Retry a single sample in a separate directory</summary>

Use the variables from step 1. Resolve the issue identified in the log, then replace `S01` with the sample ID from the report.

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

</details>
