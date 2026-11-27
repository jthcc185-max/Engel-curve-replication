# Source data: not distributed

The original workbook contains 253 respondent-level questionnaire records and is not included in this public repository.

The code and dissertation figures can be inspected without the workbook. Re-running the analysis requires local, authorized access to the original source file.

To run locally, either place the workbook in the project root under its original filename, `DT Data 完整版， 253份.xlsx`, or store it locally as `data/survey.xlsx`.

Then run:

```stata
do reproduce_engel.do
