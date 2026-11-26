/*
  Beyond Engel — Yinzhou, Ningbo.
  Reconstructed replication code for Tianhao JIN's undergraduate dissertation.
  Stata 15.1+, built-in commands only. This single file reads the original XLSX.

  Provenance: the original undergraduate do-file was not retained. This code was
  reconstructed with AI assistance from the dissertation and source workbook;
  it is not represented as the lost original code. See README.md for verification.

  Quick start: place this do-file and the original Excel workbook in the project
  root, change Stata's working directory to that folder, then run:
      do reproduce_engel.do
  If the workbook has been renamed or is stored elsewhere, pass its path:
      do reproduce_engel.do "data/survey.xlsx"

  Outputs are written to yinzhou_results/ and replace same-named generated files.
  PNGs for Figures 1-7 and Table 2 are saved in yinzhou_results/figures/.
  The source workbook is read-only. Files under paper/ contain dissertation
  comparison targets; regressions use only the 253 questionnaire records.
  Table 2 uses the recorded marginal total (N). Excel N142 differs from SUM(J142:M142).
  Model 3 uses the individual channel numerators J/L/K/M divided by column C.
*/
version 15.1
args workbook
if `"`workbook'"' == "" local workbook "DT Data 完整版， 253份.xlsx"

* Main analysis. Supporting programs are defined below, before execution.
capture program drop _yz_run
program define _yz_run
    version 15.1
    args workbook
    preserve
    _yz_import `"`workbook'"'
    _yz_motives

    * Figures 1 and 3: food share and a cubic in income measured in 10,000 RMB.
    * Use ordinary Stata float storage for generated regression variables.
    * regress estimates in double. This distinction affects Fig 5's last AIC digit.
    generate float engel = food_rmb/income_rmb
    generate float income_w = income_rmb/10000
    generate float income_w2 = income_w^2
    generate float income_w3 = income_w^3
    generate float TS = time_save*banquet_freq

    * Figures 4-7: Q7 channel spending out of an extra 1,000 RMB, divided by
    * current TOTAL MONTHLY FOOD spending from Q2. Channel zeroes remain zero.
    foreach channel in home takeout restaurant banquet {
        generate float c_`channel'_y = c_`channel'/food_rmb
    }
    _yz_paper_targets
    _yz_table2
    _yz_models
    _yz_figure2
    _yz_compare
    _yz_tables
    _yz_export_figures
    restore
end

capture program drop _yz_import
program define _yz_import
version 15.1
* Read only the columns used in the analysis. In Sheet1 the summaries at
* X:AD are Excel output, and rows 2-254 are the 253 questionnaires.
args workbook
confirm file `"`workbook'"'
import excel using `"`workbook'"', sheet("Sheet1") cellrange(A1:U1) allstring clear
assert B=="Salary (Pocket money)(RMB)" & C=="Consumption amount" & D=="Engel coefficient"
assert G=="Time saving (hour)" & H=="Party/ Banquet Frequency" & I=="Additional Income"
assert J=="Cooking at home" & K=="Restaurants" & L=="Takeout" & M=="Banquet"
assert N=="Total additional comsumption" & P=="Maintain social relationships" & Q=="Expand network"
assert O=="Willingness to spend more money in order to save time"
assert T=="Other factors drive spend money on consumption" & U=="Elasticity"

import excel income_rmb=B food_rmb=C excel_engel=D time_save=G banquet_freq=H ///
    q7_increment=I c_home=J c_restaurant=K c_takeout=L c_banquet=M q7_total_rmb=N ///
    q8_time=O q8_maintain=P q8_expand=Q q9_text=T excel_elasticity=U ///
    using `"`workbook'"', sheet("Sheet1") cellrange(A2:U254) clear
generate int excel_row = _n + 1
assert _N==253
foreach v in income_rmb food_rmb excel_engel time_save banquet_freq q7_increment ///
             c_home c_restaurant c_takeout c_banquet q7_total_rmb excel_elasticity {
    confirm numeric variable `v'
    assert !missing(`v')
}
assert income_rmb>0 & food_rmb>0 & q7_increment==1000
* Allow float-sized differences when Stata imports a cached Excel number.
assert abs(excel_engel - food_rmb/income_rmb) < 1e-6
assert abs(excel_elasticity - (q7_total_rmb/q7_increment)*(income_rmb/food_rmb)) < 1e-5
end

capture program drop _yz_motives
program define _yz_motives
* Q8 and Q9 from columns O, P, Q and T in the original questionnaire workbook.
* Input strings: q8_time, q8_maintain, q8_expand, q9_text.
* Derive each motive independently. One respondent can have multiple motives.
version 15.1

foreach question in q8_time q8_maintain q8_expand {
    confirm string variable `question'
    tempvar yesno
    generate str4 `yesno' = upper(strtrim(`question'))
    assert inlist(upper(strtrim(`question')), "YES", "NO", "")
    drop `question'
    generate byte `question' = (`yesno' == "YES") if `yesno' != ""
    drop `yesno'
}
rename q8_time q8_save
generate byte d_time = q8_save
generate byte d_sc = 1 if q8_maintain == 1 | q8_expand == 1
replace d_sc = 0 if q8_maintain == 0 & q8_expand == 0

* Table 3, literal English phrases as they occur in column T. Case and the
* spacing after a comma do not affect substring matching. Unlisted phrases
* (e.g. "Travel", "Interested in food") do not create extra positives.
confirm string variable q9_text
tempvar text
generate `text' = lower(strtrim(q9_text))
local taste  "checking out delicious food|big appetite|food quality|taste new shop|food culture|snack"
local health "health|bodybuilding|ensuring good physical development|improving life quality"
local family "buying it for family to eat|buying it for granddaughter to eat"
local mood   "easing mood|alleviating the pressure of working|alleviating the pressure of study"
local show   "conspicuous consumption|good-looking food makes for good-looking photos"
foreach motive in taste health family mood show {
    generate byte d_`motive' = regexm(`text', "``motive''") if `text' != ""
}
drop `text'
* In the supplied workbook these counts are 113, 128, 58, 83, 28, 15, 3.
* The paper omits d_show from all six regressions (three positive responses).
tabstat d_time d_sc d_taste d_health d_family d_mood d_show, statistics(n sum)
end

capture program drop _yz_table2
program define _yz_table2
* Table 2 (PDF p.16). Run after loading the workbook's 253 survey rows.
* Sheet1: B=income, C=food, I=additional income, J:M=food allocations,
* N=recorded total allocation. The source elasticity formula in U is N/I*B/C.
version 15.1
preserve
keep excel_row income_rmb food_rmb q7_increment q7_total_rmb ///
    c_home c_takeout c_restaurant c_banquet

* Recalculate both versions from the input fields. Ordinary addition
* preserves missing category values. Each row is a separate respondent.
gen double component_total_rmb = c_home + c_restaurant + c_takeout + c_banquet
gen double recorded_e = (q7_total_rmb/q7_increment) * (income_rmb/food_rmb) ///
    if income_rmb>0 & food_rmb>0 & q7_increment>0
gen double component_e = (component_total_rmb/q7_increment) * (income_rmb/food_rmb) ///
    if income_rmb>0 & food_rmb>0 & q7_increment>0
gen byte discrepancy = abs(q7_total_rmb-component_total_rmb) > 1e-8 ///
    if !missing(q7_total_rmb, component_total_rmb)

* Sheet1!X3:X6, Z3:AA6 assign each exact cutoff to the higher group.
gen byte group_id = 1 + (income_rmb>=3000) + (income_rmb>=7000) + ///
    (income_rmb>=15000) if !missing(income_rmb)

tempname tab
tempfile rows
postfile `tab' byte group_id long(n n_e n_income) double(mean_e sd_e cv_e ///
    mean_income sd_income) long(n_disagree n_component_e) ///
    double(mean_component_e sd_component_e cv_component_e) using "`rows'", replace
forvalues g=0/4 {
    local sample "if group_id==`g' | `g'==0"
    quietly count `sample'
    local n = r(N)
    quietly summarize income_rmb `sample'
    local ni = r(N)
    local mi = cond(`g'==0,r(mean),.)
    local si = cond(`g'==0,r(sd),.)
    quietly summarize recorded_e `sample'
    local ne = r(N)
    local me = r(mean)
    local se = r(sd)
    quietly count if (group_id==`g' | `g'==0) & discrepancy==1
    local nd = r(N)
    quietly summarize component_e `sample'
    post `tab' (`g') (`n') (`ne') (`ni') (`me') (`se') (`se'/`me') ///
        (`mi') (`si') (`nd') (r(N)) (r(mean)) (r(sd)) (r(sd)/r(mean))
}
postclose `tab'

* Source-cell audit. Only the Excel row number and the relevant amounts and
* elasticities are exported. In the supplied workbook this identifies N142.
export delimited excel_row q7_total_rmb component_total_rmb recorded_e component_e ///
    if discrepancy==1 using "yinzhou_results/table2_total_discrepancies.csv", replace

import delimited using "yinzhou_results/paper/elasticity_table2.csv", clear asdouble varnames(1)
foreach stat in n mean_e sd_e cv_e mean_income sd_income {
    rename `stat' paper_`stat'
}
merge 1:1 group_id using "`rows'", assert(match) nogen
sort group_id
foreach stat in n mean_e sd_e cv_e mean_income sd_income {
    local tol = cond("`stat'"=="n",0,cond(inlist("`stat'","mean_income","sd_income"),.0000005,.0005))
    gen double diff_`stat' = `stat' - paper_`stat'
    gen byte match_`stat' = abs(diff_`stat')<=`tol'+1e-12 if !missing(paper_`stat')
}
gen byte all_e_observed = n==n_e
gen byte all_income_observed = n==n_income
export delimited group_id income_group n n_e n_income mean_e sd_e cv_e mean_income sd_income ///
    paper_* diff_* match_* all_e_observed all_income_observed ///
    using "yinzhou_results/table2_raw_comparison.csv", replace
list income_group n mean_e sd_e cv_e, noobs separator(0)

rename mean_e mean_recorded_e
gen double mean_difference = mean_component_e - mean_recorded_e
foreach stat in mean sd cv {
    gen double diff_component_`stat' = `stat'_component_e - paper_`stat'_e
    gen byte match_component_`stat' = abs(diff_component_`stat')<=.0005+1e-12
}
export delimited group_id income_group n_disagree n_component_e mean_component_e ///
    sd_component_e cv_component_e mean_recorded_e mean_difference paper_mean_e ///
    paper_sd_e paper_cv_e diff_component_* match_component_* ///
    using "yinzhou_results/table2_component_sensitivity.csv", replace
restore
end

capture program drop _yz_models
program define _yz_models
* Figures 1 and 3-7. Run from the project root after preparing the survey.
* One row per respondent. All outcomes and covariates are numeric.
version 15.1

* Each command fits OLS with an intercept, conventional standard errors,
* and a 95% confidence interval. Each model uses its own complete cases.
* Model names below are temporary so user-stored estimates are preserved.
tempname m1 m2 m3a m3b m3c m3d

* Figure 1, Model 1: Engel coefficient as a cubic function of monthly income.
regress engel income_w income_w2 income_w3, level(95)
estimates store `m1'

* Figure 3, Model 2: add hours saved, banquet frequency and their product.
regress engel income_w income_w2 income_w3 time_save banquet_freq TS, level(95)
estimates store `m2'

* Figure 4, Model 3a: extra spending on home cooking / current food spending.
regress c_home_y income_w d_taste d_health d_family d_mood, level(95)
estimates store `m3a'

* Figure 5, Model 3b: extra takeout spending / current food spending.
regress c_takeout_y income_w time_save d_time d_taste d_health d_family d_mood, level(95)
estimates store `m3b'

* Figure 6, Model 3c: extra restaurant spending / current food spending.
regress c_restaurant_y income_w time_save d_time d_taste d_health d_family d_mood, level(95)
estimates store `m3c'

* Figure 7, Model 3d: extra banquet spending / current food spending.
regress c_banquet_y income_w banquet_freq d_sc d_taste d_health d_family d_mood, level(95)
estimates store `m3d'

tempname coefout fitout bval seval tval pval llval ulval crit
tempfile coefs fits
postfile `coefout' str3 model str32 term double b double se double t ///
    double p double ll double ul str3 stars using "`coefs'"
postfile `fitout' str3 model long n double ymean double ysd double r2 ///
    double f double pf double aic double bic using "`fits'"

foreach model in m1 m2 m3a m3b m3c m3d {
    quietly estimates restore ``model''
    local y "`e(depvar)'"
    local terms : colnames e(b)
    scalar `crit' = invttail(e(df_r), .025)
    foreach term of local terms {
        scalar `bval'  = _b[`term']
        scalar `seval' = _se[`term']
        scalar `tval'  = `bval' / `seval'
        scalar `pval'  = 2*ttail(e(df_r), abs(`tval'))
        scalar `llval' = `bval' - `crit'*`seval'
        scalar `ulval' = `bval' + `crit'*`seval'
        local stars = cond(`pval'<.01, "***", cond(`pval'<.05, "**", cond(`pval'<.1, "*", "")))
        if `seval' == 0 {
            display as text "  `term' has zero standard error; see regression output for omitted terms."
            scalar `llval' = .
            scalar `ulval' = .
        }
        post `coefout' ("`model'") ("`term'") (`bval') (`seval') (`tval') ///
            (`pval') (`llval') (`ulval') ("`stars'")
    }

    * The published BIC minus AIC equals e(rank)*(ln(N)-2), which fixes the
    * parameter-count convention. e(rank) includes the intercept.
    quietly summarize `y' if e(sample)
    post `fitout' ("`model'") (e(N)) (r(mean)) (r(sd)) (e(r2)) (e(F)) ///
        (Ftail(e(df_m), e(df_r), e(F))) (2*e(rank) - 2*e(ll)) ///
        (ln(e(N))*e(rank) - 2*e(ll))
    quietly estimates drop ``model''
}
postclose `coefout'
postclose `fitout'

preserve
use "`coefs'", clear
format b se t p ll ul %24.17g
export delimited using "yinzhou_results/estimated_coefficients.csv", datafmt replace
use "`fits'", clear
format ymean ysd r2 f pf aic bic %24.17g
export delimited using "yinzhou_results/estimated_fit.csv", datafmt replace
restore
end

capture program drop _yz_figure2
program define _yz_figure2
* Figure 2 (p. 22). Run on prepared survey records, one row per respondent.
* The PDF joins OLS predictions at the observed incomes (units of RMB 10,000).
* Its straight segments span the gaps between x=3, 8 and 10.
version 15.1
preserve
tempvar mark_y fit_y
quietly regress engel income_w income_w2 income_w3
quietly predict double `fit_y' if e(sample), xb
generate double `mark_y' = engel if e(sample)
keep if e(sample)

* A cubic can turn between adjacent observed incomes. Save all distinct
* real stationary points in the observed range, using full precision.
* For a quadratic or linear fit, the degree of the derivative drops.
tempname a b c disc xlo xhi r1 r2 curv handle
scalar `a' = 3 * _b[income_w3]
scalar `b' = 2 * _b[income_w2]
scalar `c' = _b[income_w]
scalar `disc' = `b'^2 - 4*`a'*`c'
scalar `r1' = .
scalar `r2' = .
if `a' != 0 & `disc' >= 0 {
    scalar `r1' = (-`b' - sqrt(`disc')) / (2*`a')
    if `disc' > 0 {
        scalar `r2' = (-`b' + sqrt(`disc')) / (2*`a')
    }
}
else if `a' == 0 & `b' != 0 {
    scalar `r1' = -`c' / `b'
}
quietly summarize income_w, meanonly
scalar `xlo' = r(min)
scalar `xhi' = r(max)
tempfile roots
postfile `handle' double(income_w monthly_rmb) str24 point_type using "`roots'"
foreach r in `r1' `r2' {
    if !missing(`r') & inrange(`r',`xlo',`xhi') {
        scalar `curv' = 2*`a'*`r' + `b'
        local kind "stationary inflection"
        if `a' == 0 | `disc' > 0 {
            if `curv' > 0 local kind "local minimum"
            if `curv' < 0 local kind "local maximum"
        }
        post `handle' (`r') (10000*`r') ("`kind'")
    }
}
postclose `handle'

* Draw all 253 observations, including ties. Only the observed income
* coordinates determine where the fitted red line can change direction.
twoway (scatter `mark_y' income_w if !missing(`mark_y'), ///
        msymbol(O) msize(small) mcolor(gs10)) ///
       (line `fit_y' income_w if !missing(`fit_y'), sort lcolor(red) lwidth(medthin)), ///
       title("Engel Curve", color(black)) ///
       xtitle("Monthly Income (10000 RMB)") ytitle("Engel Coefficient") ///
       xlabel(0(2)10, grid glcolor(gs15) glpattern(dash)) ///
       ylabel(0 "0" .5 ".5" 1 "1", angle(horizontal) grid glcolor(gs15) glpattern(dash)) ///
       xscale(range(-.2 10.2)) yscale(range(-.144 1.033)) ///
       legend(order(1 "Actual data" 2 "Cubic fit") position(3) ring(1) cols(1) region(lcolor(none))) ///
       scheme(s2color) graphregion(color(white)) plotregion(style(none) margin(zero)) ///
       xsize(10) ysize(6)
graph export "yinzhou_results/figure2_raw.png", width(1503) replace

use "`roots'", clear
sort income_w
* Write the header even when no isolated stationary point lies in range.
quietly count
if r(N) {
    export delimited using "yinzhou_results/figure2_stationary_points_raw.csv", replace
}
else {
    tempname header
    file open `header' using "yinzhou_results/figure2_stationary_points_raw.csv", write text replace
    file write `header' "income_w,monthly_rmb,point_type" _n
    file close `header'
}
restore
end

capture program drop _yz_compare
program define _yz_compare
* Compare the six survey regressions with Figures 1, 3, 4, 5, 6 and 7.
* Run after models.do from the replication folder. Both output CSVs include
* every key found in either input. Differences are computed minus published.
version 15.1
preserve
tempfile published

foreach block in coefficients fit {
    local keys model
    local fields n ymean ysd r2 f pf aic bic
    if "`block'" == "coefficients" {
        local keys model term
        local fields b se t p ll ul
    }

    foreach src in published estimated {
        local path "yinzhou_results/estimated_`block'.csv"
        if "`src'" == "published" local path "yinzhou_results/paper/model_`block'.csv"
        * Import text first, then parse straight to double. Preserve TS as an
        * uppercase term and empty significance cells as empty strings.
        import delimited using "`path'", clear varnames(1) stringcols(_all)
        isid `keys'
        foreach v of local fields {
            generate double `src'_`v' = real(`v')
            assert !missing(`src'_`v') | inlist(strtrim(`v'), "", ".")
            drop `v'
        }
        if "`block'" == "coefficients" rename stars `src'_stars
        if "`src'" == "published" save "`published'", replace
    }
    * Estimated rows are in memory. _merge=1 is estimated only, 2 is
    * published only, and 3 means the keys matched.
    merge 1:1 `keys' using "`published'"
    generate str24 status = "matched"
    replace status = "no_published_row" if _merge == 1
    replace status = "no_estimated_row" if _merge == 2
    local columns
    foreach v of local fields {
        local tol = .0005
        if "`v'" == "t" local tol = .005
        if "`v'" == "n" local tol = 0
        generate double diff_`v' = estimated_`v' - published_`v'
        generate byte match_`v' = 0 if _merge == 3
        * Half of the last displayed unit is allowed. Use a small guard
        * against floating-point error at decimal boundaries, except in N.
        replace match_`v' = abs(diff_`v') <= `tol' + (`tol' > 0)*1e-12 ///
            if _merge == 3 & !missing(diff_`v')
        replace status = "different" if status == "matched" & match_`v' == 0
        replace status = "missing_statistic" if _merge == 3 & missing(diff_`v')
        local columns `columns' published_`v' estimated_`v' diff_`v' match_`v'
    }

    if "`block'" == "coefficients" {
        generate byte match_stars = (estimated_stars == published_stars) if _merge == 3
        replace status = "different" if status == "matched" & match_stars == 0
        * A rounded published SE of 0 is legitimate. A raw SE of exactly
        * zero requires inspection (e.g. a dropped collinear covariate).
        replace status = "zero_estimated_se" if _merge == 3 & estimated_se == 0
        local columns `columns' published_stars estimated_stars match_stars
    }
    generate byte matches_paper = status == "matched"
    drop _merge
    order `keys' figure outcome status matches_paper `columns'
    sort `keys'
    export delimited using "yinzhou_results/compare_`block'.csv", replace
    quietly count if matches_paper
    display as text "Comparison (`block'): " as result r(N) as text " of " ///
        as result _N as text " rows match all published entries."
}
restore
end

capture program drop _yz_tables
program define _yz_tables
* One editable worksheet for Table 2 and one for each regression figure.
version 15.1
preserve
tempfile coef fit
import delimited using "yinzhou_results/estimated_coefficients.csv", clear varnames(1) asdouble
save "`coef'"
import delimited using "yinzhou_results/estimated_fit.csv", clear varnames(1) asdouble
save "`fit'"
import delimited using "yinzhou_results/table2_raw_comparison.csv", clear varnames(1) asdouble
keep income_group n mean_e sd_e cv_e mean_income sd_income
order income_group n mean_e sd_e cv_e mean_income sd_income
label variable income_group "Income group"
label variable n "N"
label variable mean_e "Mean elasticity"
label variable sd_e "SD elasticity"
label variable cv_e "CV elasticity"
label variable mean_income "Mean income (RMB)"
label variable sd_income "SD income (RMB)"
local book "yinzhou_results/tables.xlsx"
export excel using "`book'", sheet("Table 2") firstrow(varlabels) replace
putexcel set "`book'", sheet("Table 2") modify
putexcel A1:G1, bold border(bottom)
putexcel C2:E6, nformat("0.000")
putexcel F2:G2, nformat("0.000000")
local figures 1 3 4 5 6 7
local i 0
foreach id in m1 m2 m3a m3b m3c m3d {
    local ++i
    local fig : word `i' of `figures'
    use "`coef'", clear
    keep if model=="`id'"
    putexcel set "`book'", sheet("Figure `fig'") modify
    putexcel A1=("Linear regression - `id'")
    putexcel A3=("Term") B3=("Coef.") C3=("Std. Err.") D3=("t") E3=("p") ///
        F3=("95% CI lower") G3=("95% CI upper") H3=("Sig.")
    forvalues j=1/`=_N' {
        local row = `j'+3
        putexcel A`row'=(term[`j']) B`row'=(b[`j']) C`row'=(se[`j']) D`row'=(t[`j']) ///
            E`row'=(p[`j']) F`row'=(ll[`j']) G`row'=(ul[`j']) H`row'=(stars[`j'])
    }
    local endrow = _N+3
    putexcel A3:H3, bold border(bottom)
    putexcel B4:G`endrow', nformat("0.000")
    putexcel D4:D`endrow', nformat("0.00")
    use "`fit'", clear
    keep if model=="`id'"
    local row = `endrow'+3
    foreach pair in "N n" "R-squared r2" "F-test f" "Prob>F pf" ///
                    "Mean_DV ymean" "SD_DV ysd" "AIC aic" "BIC bic" {
        gettoken title field : pair
        local field = strtrim("`field'")
        putexcel A`row'=("`title'") B`row'=(`field'[1])
        if "`field'"!="n" putexcel B`row', nformat("0.000")
        local ++row
    }
}
restore
end

capture program drop _yz_paper_targets
program define _yz_paper_targets
* Printed comparison targets. These lines never enter an estimation command.
version 15.1
tempname h
file open `h' using "yinzhou_results/paper/elasticity_table2.csv", write text replace
file write `h' "group_id,income_group,n,mean_e,sd_e,cv_e,mean_income,sd_income" _n
file write `h' "0,Sample,253,1.451,1.767,1.218,7334.339921,8914.768022" _n
file write `h' "1,Low income,33,0.752,0.687,0.913,," _n
file write `h' "2,Low and middle income,124,1.198,1.320,1.102,," _n
file write `h' "3,Middle and high income,71,1.882,2.278,1.210,," _n
file write `h' "4,High income,25,2.401,2.368,0.986,," _n
file close `h'
file open `h' using "yinzhou_results/paper/model_coefficients.csv", write text replace
file write `h' "model,figure,outcome,term,b,se,t,p,ll,ul,stars" _n
file write `h' "m1,1,engel,income_w,-.330,.049,-6.73,.000,-.427,-.233,***" _n
file write `h' "m1,1,engel,income_w2,.084,.021,3.94,.000,.042,.126,***" _n
file write `h' "m1,1,engel,income_w3,-.006,.002,-3.24,.001,-.009,-.002,***" _n
file write `h' "m1,1,engel,_cons,.605,.024,24.99,.000,.557,.652,***" _n
file write `h' "m2,3,engel,income_w,-.366,.046,-7.91,.000,-.457,-.275,***" _n
file write `h' "m2,3,engel,income_w2,.087,.020,4.36,.000,.048,.126,***" _n
file write `h' "m2,3,engel,income_w3,-.006,.002,-3.39,.001,-.009,-.002,***" _n
file write `h' "m2,3,engel,time_save,.004,.001,3.22,.001,.001,.006,***" _n
file write `h' "m2,3,engel,banquet_freq,.024,.006,4.17,.000,.012,.035,***" _n
file write `h' "m2,3,engel,TS,.000,.000,-1.01,.315,-.001,.000," _n
file write `h' "m2,3,engel,_cons,.569,.024,23.89,.000,.523,.616,***" _n
file write `h' "m3a,4,c_home_y,income_w,-.022,.016,-1.35,.178,-.053,.010," _n
file write `h' "m3a,4,c_home_y,d_taste,.023,.035,.64,.521,-.047,.093," _n
file write `h' "m3a,4,c_home_y,d_health,-.019,.031,-.63,.529,-.080,.041," _n
file write `h' "m3a,4,c_home_y,d_family,.027,.046,.59,.553,-.063,.118," _n
file write `h' "m3a,4,c_home_y,d_mood,.053,.060,.89,.375,-.065,.172," _n
file write `h' "m3a,4,c_home_y,_cons,.105,.026,3.98,.000,.053,.157,***" _n
file write `h' "m3b,5,c_takeout_y,income_w,-.018,.008,-2.36,.019,-.034,-.003,**" _n
file write `h' "m3b,5,c_takeout_y,time_save,0,.001,.68,.496,-.001,.002," _n
file write `h' "m3b,5,c_takeout_y,d_time,.032,.014,2.27,.024,.004,.06,**" _n
file write `h' "m3b,5,c_takeout_y,d_taste,-.017,.017,-.96,.338,-.051,.018," _n
file write `h' "m3b,5,c_takeout_y,d_health,-.041,.015,-2.70,.007,-.071,-.011,***" _n
file write `h' "m3b,5,c_takeout_y,d_family,-.053,.022,-2.40,.017,-.097,-.01,**" _n
file write `h' "m3b,5,c_takeout_y,d_mood,.005,.029,.16,.874,-.053,.063," _n
file write `h' "m3b,5,c_takeout_y,_cons,.074,.014,5.45,0,.047,.101,***" _n
file write `h' "m3c,6,c_restaurant_y,income_w,-.023,.01,-2.24,.026,-.043,-.003,**" _n
file write `h' "m3c,6,c_restaurant_y,time_save,-.002,.001,-1.94,.054,-.003,0,*" _n
file write `h' "m3c,6,c_restaurant_y,d_time,.055,.019,2.96,.003,.018,.092,***" _n
file write `h' "m3c,6,c_restaurant_y,d_taste,.058,.023,2.53,.012,.013,.104,**" _n
file write `h' "m3c,6,c_restaurant_y,d_health,-.003,.02,-.16,.873,-.043,.036," _n
file write `h' "m3c,6,c_restaurant_y,d_family,-.025,.029,-.85,.394,-.083,.033," _n
file write `h' "m3c,6,c_restaurant_y,d_mood,.026,.039,.66,.512,-.051,.102," _n
file write `h' "m3c,6,c_restaurant_y,_cons,.086,.018,4.81,0,.051,.122,***" _n
file write `h' "m3d,7,c_banquet_y,income_w,-.003,.005,-.71,.481,-.012,.006," _n
file write `h' "m3d,7,c_banquet_y,banquet_freq,.005,.002,3.05,.003,.002,.008,***" _n
file write `h' "m3d,7,c_banquet_y,d_sc,.011,.009,1.25,.211,-.006,.028," _n
file write `h' "m3d,7,c_banquet_y,d_taste,.011,.01,1.08,.28,-.009,.032," _n
file write `h' "m3d,7,c_banquet_y,d_health,.004,.009,.41,.681,-.014,.022," _n
file write `h' "m3d,7,c_banquet_y,d_family,-.007,.013,-.54,.587,-.034,.019," _n
file write `h' "m3d,7,c_banquet_y,d_mood,-.034,.018,-1.96,.051,-.069,0,*" _n
file write `h' "m3d,7,c_banquet_y,_cons,.014,.008,1.73,.085,-.002,.03,*" _n
file close `h'
file open `h' using "yinzhou_results/paper/model_fit.csv", write text replace
file write `h' "model,figure,outcome,n,ymean,ysd,r2,f,pf,aic,bic" _n
file write `h' "m1,1,engel,253,.434,.193,.237,25.827,.000,-175.680,-161.546" _n
file write `h' "m2,3,engel,253,.434,.193,.347,21.763,.000,-208.864,-184.130" _n
file write `h' "m3a,4,c_home_y,253,.094,.223,.017,.838,.524,-34.658,-13.458" _n
file write `h' "m3b,5,c_takeout_y,253,.055,.110,.073,2.773,.009,-402.215,-373.948" _n
file write `h' "m3c,6,c_restaurant_y,253,.095,.148,.099,3.859,.001,-260.641,-232.374" _n
file write `h' "m3d,7,c_banquet_y,253,.027,.066,.080,3.064,.004,-663.125,-634.858" _n
file close `h'
end

* Standalone PNGs for every empirical figure in the dissertation.
capture program drop _yz_image_plot
program define _yz_image_plot
    version 15.1
    args name ymax height lines
    * y, x, side and value are label positions and strings from the table.
    * Put labels in the plotting rectangle; no axis or marker is needed.
    twoway (scatter y x if side==0, msymbol(none) mlabel(value) mlabpos(0) mlabgap(0) mlabsize(medsmall) mlabcolor(black)) ///
        (scatter y x if side==1, msymbol(none) mlabel(value) mlabpos(3) mlabgap(0) mlabsize(medsmall) mlabcolor(black)) ///
        (scatter y x if side==2, msymbol(none) mlabel(value) mlabpos(3) mlabgap(0) mlabsize(medlarge) mlabcolor(black)), ///
        scheme(s2color) legend(off) xscale(off range(0 100)) yscale(off range(0 `ymax')) ///
        xlabel(none) ylabel(none) xtitle("") ytitle("") yline(`lines', lwidth(vthin) lcolor(gs7)) ///
        graphregion(color(white) margin(small)) plotregion(margin(zero) lstyle(none)) ///
        xsize(10.8) ysize(`height') name(yz_table_image, replace)
    graph export "yinzhou_results/figures/`name'.png", name(yz_table_image) width(2400) replace
end

capture program drop _yz_export_figures
program define _yz_export_figures
    version 15.1
    preserve
    capture mkdir "yinzhou_results/figures"
    copy "yinzhou_results/figure2_raw.png" "yinzhou_results/figures/Figure_2.png", replace
    tempfile coefs fits layout
    tempname rows
    quietly import delimited using "yinzhou_results/estimated_coefficients.csv", varnames(1) asdouble clear
    quietly save "`coefs'"
    quietly import delimited using "yinzhou_results/estimated_fit.csv", varnames(1) asdouble clear
    quietly save "`fits'"
    local ids m1 m2 m3a m3b m3c m3d
    local figures 1 3 4 5 6 7
    local outcomes engel engel c_home_y c_takeout_y c_restaurant_y c_banquet_y
    forvalues i=1/6 {
        local id : word `i' of `ids'
        local fig : word `i' of `figures'
        local outcome : word `i' of `outcomes'
        local model = substr("`id'",2,.)
        quietly use "`coefs'", clear
        quietly keep if model=="`id'"
        local k = _N
        local header = `k'+7
        local ymax = `header'+2.5
        local height = .30*`ymax'
        postfile `rows' double(y x) byte side str96 value using "`layout'", replace
        post `rows' (`header'+1.6) (1) (2) ("{bf:Figure `fig'. Model `model'}")
        post `rows' (`header') (1) (1) ("{bf:`outcome'}")
        local xcols 31 44 55 65 77 88 97
        local labels "Coef. Std.Err. t p Lower Upper Sig."
        forvalues j=1/7 {
            local xpos : word `j' of `xcols'
            local label : word `j' of `labels'
            if `j'==5 local label "95% CI low"
            if `j'==6 local label "95% CI high"
            post `rows' (`header') (`xpos') (0) ("{bf:`label'}")
        }
        forvalues row=1/`k' {
            local ypos = `header'-`row'
            local rowname = term[`row']
            if "`rowname'"=="_cons" local rowname "Constant"
            post `rows' (`ypos') (1) (1) ("`rowname'")
            local metrics b se t p ll ul
            forvalues j=1/6 {
                local metric : word `j' of `metrics'
                local xpos : word `j' of `xcols'
                local fmt = cond("`metric'"=="t","%9.2f","%9.3f")
                local printed = strtrim(string(`metric'[`row'],"`fmt'"))
                if real("`printed'")==0 local printed = strtrim(string(0,"`fmt'"))
                post `rows' (`ypos') (`xpos') (0) ("`printed'")
            }
            post `rows' (`ypos') (97) (0) (stars[`row'])
        }
        quietly use "`fits'", clear
        quietly keep if model=="`id'"
        assert _N==1
        local metriclist ymean ysd r2 n f pf aic bic
        local caption1 "Mean dependent var"
        local caption2 "SD dependent var"
        local caption3 "R-squared"
        local caption4 "Number of obs"
        local caption5 "F-test"
        local caption6 "Prob > F"
        local caption7 "Akaike crit. (AIC)"
        local caption8 "Bayesian crit. (BIC)"
        forvalues j=1/8 {
            local metric : word `j' of `metriclist'
            local ypos = 5.7-floor((`j'-1)/2)
            local left = cond(mod(`j',2),1,51)
            local center = cond(mod(`j',2),38,88)
            local fmt = cond("`metric'"=="n","%9.0f","%9.3f")
            local printed = strtrim(string(`metric'[1],"`fmt'"))
            post `rows' (`ypos') (`left') (1) ("`caption`j''")
            post `rows' (`ypos') (`center') (0) ("`printed'")
        }
        post `rows' (1) (1) (1) ("*** p<0.01, ** p<0.05, * p<0.10")
        postclose `rows'
        quietly use "`layout'", clear
        local top = `header'+.65
        local mid = `header'-.55
        _yz_image_plot Figure_`fig' `ymax' `height' "`top' `mid' 6.42 1.98"
    }
    quietly import delimited using "yinzhou_results/table2_raw_comparison.csv", varnames(1) asdouble clear
    sort group_id
    postfile `rows' double(y x) byte side str96 value using "`layout'", replace
    post `rows' (8.8) (1) (2) ("{bf:Table 2. Income elasticity by income group}")
    post `rows' (7.4) (1) (1) ("{bf:Income group}")
    local xs 27 39 51 63 77 92
    local topnames N Mean SD CV Mean SD
    local fields n mean_e sd_e cv_e mean_income sd_income
    forvalues j=1/6 {
        local xpos : word `j' of `xs'
        local title : word `j' of `topnames'
        post `rows' (7.4) (`xpos') (0) ("{bf:`title'}")
        if inrange(`j',2,4) post `rows' (6.7) (`xpos') (0) ("elasticity")
        if inrange(`j',5,6) post `rows' (6.7) (`xpos') (0) ("income, RMB")
    }
    forvalues row=1/`=_N' {
        local ypos = 6.25-`row'
        post `rows' (`ypos') (1) (1) (income_group[`row'])
        forvalues j=1/6 {
            local xpos : word `j' of `xs'
            local metric : word `j' of `fields'
            local fmt = cond(`j'==1,"%9.0f",cond(`j'>=5,"%15.6f","%9.3f"))
            if !missing(`metric'[`row']) post `rows' (`ypos') (`xpos') (0) (strtrim(string(`metric'[`row'],"`fmt'")))
        }
    }
    postclose `rows'
    quietly use "`layout'", clear
    _yz_image_plot Table_2 10 3.7 "8.05 6.10 .62"
    capture graph drop yz_table_image
    restore
end


* Run without changing the user's working directory or source workbook.
confirm file `"`workbook'"'
capture mkdir "yinzhou_results"
capture mkdir "yinzhou_results/paper"
tempname logfile
local previous_more = c(more)
log using "yinzhou_results/replication.log", name(`logfile') text replace
set more off
capture noisily _yz_run `"`workbook'"'
local return_code = _rc
set more `previous_more'
log close `logfile'
if `return_code' exit `return_code'
display as result "Finished. See yinzhou_results/ for Figures 1-7, Table 2, regression tables and comparisons."
