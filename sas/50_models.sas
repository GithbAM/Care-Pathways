/* 50_models.sas - landmark analysis on day &landmark, diabetes population.
   SAS port of pipeline/50_models.qmd: PROC GENMOD (GEE, empirical standard
   errors) and PROC PHREG (robust sandwich variance clustered on the person). */

/* 1. Landmark population ------------------------------------------------------- */
data lmk;
  set cp.cohort;
  where diabetes_claims = 1
    and (missing(death_date) or death_date > discharge_date + &landmark)
    and (missing(days_to_readmit) or days_to_readmit > &landmark);
  length los_group $3 prior_group $2;
  exposed = contact_7;
  y = (not missing(days_to_readmit) and days_to_readmit <= &followup);
  stop_day = min(ifn(y = 1, days_to_readmit, &followup), coalesce(days_to_death, &followup));
  time_lm = stop_day - &landmark;

  if      los_days <= 2 then los_group = "0-2";
  else if los_days <= 4 then los_group = "3-4";
  else if los_days <= 7 then los_group = "5-7";
  else                       los_group = "8+";

  if      n_prior_episodes = 0 then prior_group = "0";
  else if n_prior_episodes = 1 then prior_group = "1";
  else if n_prior_episodes = 2 then prior_group = "2";
  else                              prior_group = "3+";
run;

proc sort data=lmk;
  by person_id discharge_date;
run;

title "Landmark population (SAS)";
proc sql;
  select case when exposed = 1 then "contact on days 1-7" else "no contact on days 1-7" end
           as exposure length=24,
         count(*) as index_discharges format=comma12.,
         count(distinct person_id) as persons format=comma12.,
         sum(y) as readmissions_8_30 format=comma12.,
         100 * mean(y) as risk_percent format=8.2
  from lmk
  group by calculated exposure;
quit;
title;

/* 2. Models ------------------------------------------------------------------------ */
/* Same reference levels as R (treatment contrasts). */
%let classes = age_group(ref="65-74") sex(ref="F") los_group(ref="0-2")
               prior_group(ref="0") index_year(ref="2009");
%let adj = age_group sex los_group prior_group index_year
           prior_alzhdmta prior_chf prior_chrnkidn prior_cncr prior_copd
           prior_depressn prior_ischmcht prior_osteoprs prior_ra_oa prior_strketia;

data est_sas;
  length model $40 measure $2 coef se estimate lower upper p 8;
  stop;
run;

%macro gee(label, covars, classes, corr);
  ods select none;
  proc genmod data=lmk;
    class person_id &classes / param=ref;
    model y(event="1") = exposed &covars / dist=bin link=logit;
    repeated subject=person_id / type=&corr;
    ods output GEEEmpPEst=_g;
  run;
  ods select all;
  data _g;
    length model $40 measure $2;
    set _g(where=(Parm = "exposed"));
    model = "&label";
    measure = "OR";
    coef = Estimate;
    se = StdErr;
    estimate = exp(coef);
    lower = exp(coef - probit(0.975) * se);
    upper = exp(coef + probit(0.975) * se);
    p = ProbZ;
    keep model measure coef se estimate lower upper p;
  run;
  proc append base=est_sas data=_g force;
  run;
%mend gee;

%macro cox(label, covars, classes);
  ods select none;
  proc phreg data=lmk covs(aggregate);
    %if %length(&classes) %then %do;
      class &classes / param=ref;
    %end;
    model time_lm*y(0) = exposed &covars / ties=efron risklimits;
    id person_id;
    ods output ParameterEstimates=_c;
  run;
  ods select all;
  data _c;
    length model $40 measure $2;
    set _c(where=(Parameter = "exposed"));
    model = "&label";
    measure = "HR";
    coef = Estimate;
    se = StdErr;          /* robust standard error with COVS(AGGREGATE) */
    estimate = HazardRatio;
    lower = HRLowerCL;
    upper = HRUpperCL;
    p = ProbChiSq;
    keep model measure coef se estimate lower upper p;
  run;
  proc append base=est_sas data=_c force;
  run;
%mend cox;

%gee(%str(GEE exchangeable, crude),    ,       ,         exch)
%gee(%str(GEE exchangeable, adjusted), &adj,   &classes, exch)
%gee(%str(GEE independence, adjusted), &adj,   &classes, ind)
%cox(%str(Cox robust, crude),          ,       )
%cox(%str(Cox robust, adjusted),       &adj,   &classes)

title "Exposure estimates (SAS)";
proc print data=est_sas noobs;
  format coef se 10.6 estimate lower upper 8.3 p pvalue6.4;
run;
title;

options missing=' ';
proc export data=est_sas outfile="&cohort_dir/estimates_sas.csv" dbms=csv replace;
run;
options missing='.';
