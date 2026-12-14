# RNA-seq alignment for the HCC immunotherapy study

[Study overview](README.md) · [Mapping script](scripts/Mapping.sh) · [Quality control](#quality-control)

I used Bash and STAR to align trimmed paired-end tumor RNA-seq reads to the human genome. Each sample ID links a pair of FASTQ files to a coordinate-sorted BAM file and a STAR alignment report. The team used featureCounts for downstream gene quantification across 69 tumor samples.

| Step | Input | Output |
| --- | --- | --- |
| Reference indexing | hg38 FASTA and GENCODE v49 annotation | STAR genome index |
| Paired-end alignment | Trimmed FASTQ pairs and genome index | Coordinate-sorted BAM files |
| Quality review | BAM files and STAR reports | Sample-level integrity checks and mapping metrics |

## Run the workflow

The [study script](https://github.com/Mariam000v/HCC-lncRNA-Immunotherapy/blob/a96d60e8b043fc32a4cd20bf30ecaff77997693a/scripts/Mapping.sh) ran two STAR jobs at a time with eight threads per sample. The [current version](scripts/Mapping.sh) retains those defaults and adds configurable paths, input validation, per-job status checks and BAM integrity checks for reuse.

### 1. Prepare the inputs

Use Bash on Linux with STAR, zcat and samtools on your PATH. Run the commands from the repository root in the same shell. The reference and trimmed reads are external inputs.

```bash
export PROJECT_DIR="$HOME/proj_lncRNA_immuno"
ref="$PROJECT_DIR/refdata/hg38"
```

| Location under `PROJECT_DIR` | Required files |
| --- | --- |
| `refdata/hg38/` | `hg38.fasta` and the uncompressed [GENCODE v49 GTF](https://ftp.ebi.ac.uk/pub/databases/gencode/Gencode_human/release_49/gencode.v49.chr_patch_hapl_scaff.annotation.gtf.gz) |
| `data/trimmed_reads/` | One pair per sample, e.g. `S01_1_trimmed.fastq.gz` and `S01_2_trimmed.fastq.gz` |

Check that the reference sequence names and contigs match the annotation. Start sample IDs with a letter or digit and use only letters, digits, dots, underscores or hyphens.

### 2. Build the index once

Skip this step if a compatible index already exists. Use a fresh index directory for a new build.

```bash
(
  set -eu
  mkdir "$ref/STAR_index"
  STAR --runThreadN 8 \
       --runMode genomeGenerate \
       --genomeDir "$ref/STAR_index" \
       --genomeFastaFiles "$ref/hg38.fasta" \
       --sjdbGTFfile "$ref/gencode.v49.chr_patch_hapl_scaff.annotation.gtf"
)
```

### 3. Align the read pairs

Allow space for both sorted BAMs and temporary sorting files. Choose concurrency based on available memory, CPU and storage. The script creates the output directories and expects them to be empty.

```bash
PARALLEL_JOBS=2 THREADS=8 bash scripts/Mapping.sh
```

The script checks read pairs and index files before starting, waits for each STAR process and runs `samtools quickcheck` on each BAM. A successful exit confirms these checks completed. Review the mapping metrics before counting.

## Quality control

| Output |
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
