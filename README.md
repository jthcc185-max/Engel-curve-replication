# Beyond Engel: Stata Replication

This repository contains Stata replication code for my undergraduate dissertation:

**Tianhao JIN**, *Beyond Engel: Eating as Time Assets and Social Capital—Micro Evidence from Yinzhou, Ningbo*.

The analysis uses 253 questionnaire records to examine food expenditure, income, time saving, and social motives.

## Code provenance

The original undergraduate Stata do-file was not retained. The code in this repository was reconstructed with AI assistance from the dissertation and the original survey workbook. It is a verified reconstruction, not the recovered original do-file.

## Requirements

- Stata 15.1 or newer
- No user-written Stata packages are required

The saved Stata validation run used Stata 19.5 and completed with return code 0.

## Source data and privacy

The original survey workbook contains respondent-level questionnaire records and is not included in this public repository.

To run the analysis locally, place the workbook in the project folder under its original filename:

`DT Data 完整版， 253份.xlsx`

Alternatively, store it locally as `data/survey.xlsx`. Do not upload the source workbook to GitHub.

## Run the analysis

Open Stata and change the working directory to the local project folder:

```stata
cd "/path/to/Engel-curve-replication"
```

If the workbook has its original filename and is in the project folder, run:

```stata
do reproduce_engel.do
```

If it is stored locally as `data/survey.xlsx`, run:

```stata
do reproduce_engel.do "data/survey.xlsx"
```

The program reads the workbook without modifying it. Results are written to `yinzhou_results/`.

## Dissertation outputs

| Dissertation item | Analysis |
|---|---|
| Figure 1 | Engel coefficient regressed on income, income squared, and income cubed |
| Figure 2 | Scatterplot and cubic OLS fitted Engel curve |
| Figure 3 | Model 1 plus time saving, banquet frequency, and their interaction |
| Figure 4 | Additional home-cooking expenditure model |
| Figure 5 | Additional takeout expenditure model |
| Figure 6 | Additional restaurant expenditure model |
| Figure 7 | Additional banquet expenditure model |
| Table 2 | Income elasticity by income group |

All six regression models use ordinary least squares with an intercept, conventional standard errors, and 95% confidence intervals.

## Verification

- All six models use 253 observations.
- An independent numerical check using the original workbook reproduced every model coefficient to floating-point precision.
- All 41 coefficient rows and 48 model-summary statistics match the dissertation at its displayed precision.
- Table 2 was independently recalculated from the source workbook.

## Table 2 source-data note

In Excel row 142, the recorded total additional expenditure differs from the sum of its four component allocations. The main Table 2 calculation retains the recorded total used in the dissertation. A component-sum sensitivity comparison is also generated. The source data are never silently changed.
