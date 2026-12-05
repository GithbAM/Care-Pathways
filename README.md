# Care pathways after institutional discharge

**A transposable SAS/R pipeline for administrative health data**
*Parcours de soins après une sortie d'institution : pipeline SAS/R transposable sur données médico-administratives*

> **Scope.** A public methodological project, in progress, built on **synthetic** data. It demonstrates a workflow, not health findings: no real-data results, no SNDS authorisation, no access to British Columbia data. CMS describes the source files as having very limited inferential value.

The project rehearses the work of an analyst on administrative health data, from raw claims to a documented cohort and to models for repeated events, in **R and SAS**, with the two implementations checked against each other. The analysis design follows studies of opioid agonist treatment after release from correctional facilities in British Columbia (Palis *et al.*, 2022): an exit from an institution as the unit of analysis, an exposure in a short window after it, outcomes counted afterwards, and several exits per person. Here, the exit is a hospital discharge.

**Methods note (2 pages):** [`docs/methods_note.qmd`](docs/methods_note.qmd)

---

## Question

Among people with diabetes discharged from hospital, is an ambulatory contact on days 1–7 after discharge associated with readmission on days 8–30?

## Data

[CMS 2008–2010 Data Entrepreneurs' Synthetic Public Use File (DE-SynPUF)](https://www.cms.gov/Research-Statistics-Data-and-Systems/Downloadable-Public-Use-Files/SynPUFs/DESample01), Sample 1 of 20:

| File | Size |
|---|---|
| Beneficiary summaries 2008, 2009, 2010 | 116,352 people |
| Inpatient claims | 66,705 stays |
| Outpatient claims | 790,790 claims |
| Carrier claims (physicians and suppliers) | 4.74 million claims |
| Prescription drug events | 5.55 million events |

The data are downloaded by the pipeline and never committed to this repository.

## Results at a glance

**Flow of index discharges**

| Step | Index discharges | Persons |
|---|---:|---:|
| Inpatient stays | 66,705 | 37,780 |
| Episodes, transfers chained | 64,269 | 37,780 |
| Discharge from 2009-01-01 to 2010-12-01 | 38,091 | 28,107 |
| Recorded death after the discharge | 38,088 | 28,105 |
| Part A and B every month, no HMO month | 23,572 | 17,470 |
| Diabetes, claims-based definition | 15,813 | 11,384 |
| Alive and not readmitted on day 7 (analysed) | 15,555 | 11,376 |

**Ambulatory contact on days 1–7 and readmission on days 8–30**

| Model | Crude [95% CI] | Adjusted [95% CI] |
|---|---|---|
| GEE, exchangeable correlation: odds ratio | 1.32 [1.12; 1.56] | 1.11 [0.95; 1.30] |
| GEE, independence: odds ratio | 1.38 | 1.11 [0.96; 1.28] |
| Cox, robust variance: hazard ratio | 1.37 [1.20; 1.57] | 1.10 [0.96; 1.27] |

**R = SAS**

| Comparison | Result |
|---|---|
| Flow, six cohort steps | identical counts |
| Cohort, 23,572 rows × 34 variables | no mismatch |
| Independence GEE and Cox | coefficients and robust standard errors identical to six decimals |
| Exchangeable GEE | differences below 3 × 10⁻⁵ (different moment estimators of the working correlation) |

## Design choices

Each rule follows from a profile of the built tables ([`pipeline/35_profile_cm.qmd`](pipeline/35_profile_cm.qmd)).

| Finding | Decision |
|---|---|
| Birth and death dates all fall on the 1st of the month | Death is not an outcome; an index is kept only if the recorded death date is after the discharge; follow-up is censored at that date |
| No claim or dispensing follows a recorded death | Nothing to correct |
| Coverage is a count of months per calendar year | Continuous-enrollment rule approximated; HMO months excluded (Medicare Advantage claims are incomplete in real data) |
| 2010 holds about half the discharges of 2009 | Index year in every model |
| Placeholder codes (`OTHER`, `XX000`) | Cannot match a case definition; kept and counted |
| Days' supply rounded to 10 days, 0 in 2.1% of events | Not used |

Cohort rules: stays starting at most one day after a discharge are chained into one episode; 365 days of history and 30 days of follow-up inside the data; diabetes defined by ICD-9-CM 250.xx on at least one inpatient stay or at least two ambulatory claims on different dates (agreement with the CMS chronic-condition flag: 74.5%, Cohen's kappa 0.42). Analysis: landmark on day 7 against immortal-time bias; GEE with exchangeable and independence working correlations; Cox model with variance clustered on the person and Efron ties; proportional hazards checked with scaled Schoenfeld residuals.

## Repository layout

```
docs/methods_note.qmd                  two-page methods note
pipeline/00_download_desynpuf.qmd      download and extraction
pipeline/10_utils.qmd                  shared helpers: parsing, codes, I/O, QC log, suppression
pipeline/20_adapter_desynpuf.qmd       DE-SynPUF → common model
pipeline/30_run_adapter.qmd            runs the adapter, QC log and manifest
pipeline/35_profile_cm.qmd             profile of the built tables
pipeline/40_cohort.qmd                 index discharges, eligibility, outcomes
pipeline/50_models.qmd                 landmark analysis, GEE, Cox
pipeline/60_sas_check.qmd              R = SAS comparison
sas/                                   SAS port (setup, import, cohort, models)
```

## Limitations

- Synthetic data: relationships between variables are only partly preserved.
- Simplified case definition, from diagnosis codes only.
- Ambulatory contact is non-specific: the common model has no procedure codes yet.
- Month-level death dates; coverage approximated from yearly counts; the HMO exclusion restricts the cohort to fee-for-service beneficiaries.

## Roadmap

- Sensitivity analysis keeping HMO months; competing risk of death.
- Encounter table with procedure codes (office visits); NDC-to-drug-class mapping.
- **SNDS (synthetic data from the Health Data Hub):** second adapter; diabetes case definitions of Santé publique France and of the CNAM disease mapping, compared; follow-up indicators.
- Complications from hospital data, care pathway after hospitalisation, social inequalities.
- Opioid agonist treatment after release, with the SNDS detention module.

## References

- Centers for Medicare & Medicaid Services. *2008–2010 Data Entrepreneurs' Synthetic Public Use File (DE-SynPUF)* and DE 1.0 Codebook.
- Palis H, Zhao B, Young P, Korchinski M, Greiner L, Nicholls TL, Slaunwhite A (2022). Stimulant use disorder diagnosis and opioid agonist treatment dispensation following release from prison: a cohort study. *Substance Abuse Treatment, Prevention, and Policy* 17:77. doi:[10.1186/s13011-022-00504-z](https://doi.org/10.1186/s13011-022-00504-z)

## En bref (français)

Projet méthodologique public, en cours de mise en œuvre, sur données synthétiques : de factures Medicare brutes à une cohorte documentée de sorties d'hospitalisation, puis à l'analyse d'événements répétés (GEE, Cox), en R et en SAS avec des résultats identiques. Le modèle commun est indépendant de la source : la prochaine étape est un adaptateur pour les données synthétiques du SNDS (DCIR, PMSI), avec les définitions de cas de Santé publique France et de la cartographie de l'Assurance maladie.

---

Markus Alberi · [markus.alberi1@gmail.com](mailto:markus.alberi1@gmail.com) · [github.com/GithbAM](https://github.com/GithbAM)
