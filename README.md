# Long non-coding RNAs and immunotherapy response in liver cancer

[Read the preprint](https://doi.org/10.21203/rs.3.rs-10483008/v1) · [PDF](preprint.pdf) · [RNA-seq data](https://www.ncbi.nlm.nih.gov/bioproject/PRJNA1291082) · [My contribution](#my-contribution)

**Can long non-coding RNAs (lncRNAs) help track how hepatocellular carcinoma (HCC) changes during immunotherapy?**

Our team analyzed 69 tumor samples from a study of nivolumab and ipilimumab. We found little evidence that pretreatment expression distinguished responders from nonresponders. In responders, however, lncRNA expression changed alongside immune signaling during treatment. We identified **12 candidate lncRNAs** for future studies of treatment monitoring.

## Why study lncRNAs?

Long non-coding RNAs are transcripts longer than 200 nucleotides that generally do not encode proteins. Some help regulate gene expression. In a tumor biopsy, changes in their abundance can also reflect changes in the immune cells present. That makes them interesting candidates for tracking how the tumor environment changes during immune checkpoint blockade.

We asked three questions:

1. Before treatment, does gene expression differ by clinical response or tumor stage?
2. Among responders, which lncRNAs change during treatment, and do the same transcripts change in intermediate and advanced disease?
3. Which immune pathways track with those changes, and how do candidate transcripts behave in an independent liver cancer dataset?

## My contribution

I’m **Mariam A. Mohamed**, a co-author of the preprint. My work focused on upstream RNA-seq processing and read alignment using Bash and STAR. The analyses and findings below describe our team's work.

This study began as the final project of my HackBio NGS internship, in collaboration with our mentor and fellow interns. HackBio provided computing resources and technical support.

### Original alignment code

| File | Role |
| --- | --- |
| [Mapping.sh](scripts/Mapping.sh) | Align trimmed paired-end reads with STAR in batches of two samples and write coordinate-sorted BAM files. |
| [redo_mapping.sh](scripts/redo_mapping.sh) | Retry selected samples from a list of failed alignments. |
| [Alignment workflow](alignment_workflow.md) | Document reference preparation, indexing, checks for empty BAM files and the recovery process. |

> [!WARNING]
> These are archival copies from the [original project](https://github.com/Mariam000v/hackbio_internship2025_NGS/tree/5420aeb9b6543e9ce7158e35bbd53e8e1742becd/Final%20Project). Review before running. The retry script and workflow include deletion commands that can remove outputs and logs. The scripts assume specific local paths. The workflow refers to `mapping.sh` in lowercase, while the file is named `Mapping.sh`.
>
> The original batch script can report success after a failed job. In the retry script, `((N++))` can trigger an early exit under `set -e` on the first iteration. Check individual STAR logs and outputs before drawing conclusions.

## Study design

| Feature | Details |
| --- | --- |
| Primary data | [NCBI BioProject PRJNA1291082](https://www.ncbi.nlm.nih.gov/bioproject/PRJNA1291082), National Taiwan University Hospital |
| Original cohort | 38 patients, with 38 pretreatment and 32 post-treatment tumor samples |
| Analysis set | 69 samples after excluding one stage A sample without a corresponding post-treatment sample |
| Disease stage | Barcelona Clinic Liver Cancer (BCLC) stages B and C |
| Response assessment | RECIST classification from the source study |
| Independent comparison | [TCGA-LIHC](https://portal.gdc.cancer.gov/projects/TCGA-LIHC), tumor versus adjacent normal liver tissue |

## Findings

### 1. Baseline expression offered limited evidence for predicting response

The baseline comparison did not identify significant transcriptomic differences between responders and nonresponders. An exploratory comparison of stages B and C identified lncRNAs associated with mitochondrial electron transport and development. These stage differences diminished after treatment.

![Cohort composition, baseline stage comparison and enrichment of associated genes](figure-1.png)

*Figure 1. Cohort and stage-associated expression patterns. Source: Ogunleye et al., 2026, Figure 1.*

### 2. Different transcripts pointed to shared immune pathways

Among responders, fewer than 11% of treatment-associated lncRNAs overlapped between stages B and C. Yet both stages showed links to interferon signaling, cytokine activity and activation of B cells, T cells and natural killer cells. The overlap was clearer at the pathway level than at the level of individual transcripts.

### 3. Twelve candidates emerged for further study

The team compared lncRNAs that increased in responders with expression in TCGA-LIHC. Of the 12 candidates selected, 11 were already more abundant in tumors than in adjacent normal liver. This suggests that interpreting treatment response as a return to normal liver expression would miss part of the biology.

![Responder expression heatmap, stage overlap, pathway enrichment and TCGA comparison](figure-2.png)

*Figure 2. Panels A–B show expression changes and overlap between stages. Panels C–D show pathway associations. Panel E shows the TCGA comparison. Source: Ogunleye et al., 2026, Figure 2.*

## Computational workflow

| Step | Approach reported in the preprint |
| --- | --- |
| Read quality | Inspect FASTQ reads with FastQC, summarize reports with MultiQC and trim adapters and low-quality bases with fastp. |
| Alignment | Align trimmed paired-end reads to the human reference genome (hg38) with STAR. |
| Gene counts | Use featureCounts 2.0.6 with GENCODE v49 to quantify 86,369 features across 69 samples. |
| Differential expression | Analyze gene counts in DESeq2 and identify lncRNAs using Ensembl release 116. |
| Co-expression | Calculate Pearson correlations between lncRNAs and protein-coding transcripts using normalized counts. The main analysis used an absolute correlation of at least 0.90. |
| Functional enrichment | Test the associated protein-coding genes for enriched biological functions with g:Profiler, using FDR < 0.05. |
| Independent comparison | Compare candidate expression in TCGA-LIHC using TCGAbiolinks 2.34.1 and SummarizedExperiment 1.36.0. |

**Environment:** Bash on Ubuntu 22.04 and R 4.2.2.

**Statistical note:** The methods report an FDR below 0.05 and an absolute log₂ fold change above 2 for general differential expression. The exploratory baseline stage comparison of lncRNAs used nominal *p* ≤ 0.05 without multiple-testing correction. Those associations are particularly susceptible to false positives.

## Interpretation and limitations

- **Monitoring and prediction answer different questions.** Changes observed in responders during therapy cannot establish who will respond before therapy begins.
- **Bulk RNA-seq combines signals from multiple cell types.** Changes in immune-cell abundance could explain some of the observed correlations. Co-expression alone cannot establish that an lncRNA regulates an immune pathway.
- **The TCGA comparison addresses tumor biology.** Testing whether the panel tracks clinical response requires an independent immunotherapy cohort with longitudinal samples and response labels.

## Materials and citation

This repository documents the study and my contribution. It includes the preprint and its two figures. The scripts cover read alignment only. Downstream analysis code, raw reads and supplementary tables are not bundled here. The original study data are linked above. The [preprint page](https://www.researchsquare.com/article/rs-10483008/v1) lists the supplementary workbook.

Ogunleye A, El-Tony Y, Adegite AA, Igwezeke FO, Mahdi SM, **Mohamed MA**, Orimolade T, Osatoyinbo O. *Exploring lncRNAs as Biomarkers for Monitoring Hepatocellular Carcinoma Immunotherapy Response.* Research Square, version 1, 28 July 2026. [doi:10.21203/rs.3.rs-10483008/v1](https://doi.org/10.21203/rs.3.rs-10483008/v1).

The linked version is a preprint. The PDF and figures are reproduced from [Ogunleye et al. (2026)](https://doi.org/10.21203/rs.3.rs-10483008/v1) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Figures were extracted as PNG files without changes to their scientific content. The summaries and captions here are adapted for this repository.
