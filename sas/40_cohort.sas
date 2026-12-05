/* 40_cohort.sas - index discharges and follow-up.
   SAS port of pipeline/40_cohort.qmd, written independently from the same
   common-model tables; pipeline/60_sas_check.qmd compares the two outputs. */

data flow;
  length step $80 n_index n_persons 8;
  stop;
run;

/* 1. Hospital episodes ---------------------------------------------------- */
/* A stay starting at most &gap days after the latest discharge so far
   continues the episode (transfers are not readmissions). */
%flow(inpatient stays, cp.stay)

proc sort data=cp.stay out=stay;
  by person_id admit_date discharge_date;
run;

data stay_ep;
  set stay;
  by person_id;
  retain episode_seq max_discharge;
  if first.person_id then do;
    episode_seq = 1;
    max_discharge = discharge_date;
  end;
  else do;
    if admit_date > max_discharge + &gap then episode_seq = episode_seq + 1;
    max_discharge = max(max_discharge, discharge_date);
  end;
run;

proc sql;
  create table ep0 as
  select person_id, episode_seq,
         min(admit_date)     as admit_date     format=yymmdd10.,
         max(discharge_date) as discharge_date format=yymmdd10.,
         count(*)            as n_stays
  from stay_ep
  group by person_id, episode_seq
  order by person_id, episode_seq;
quit;

/* Admission date of the person's next episode: one-to-one merge with the
   same table shifted by one row. */
data ep;
  merge ep0
        ep0(firstobs=2 keep=person_id admit_date
            rename=(person_id=_next_person admit_date=_next_admit));
  length episode_id $24;
  episode_id = cats(person_id, "_", put(episode_seq, z3.));
  los_days = discharge_date - admit_date;
  if _next_person = person_id then next_admit_date = _next_admit;
  else next_admit_date = .;
  format next_admit_date yymmdd10.;
  drop _next_person _next_admit;
run;
%flow(hospital episodes (transfers chained), ep)

/* 2. Index window and death ------------------------------------------------ */
proc sql;
  create table idx_win as
  select e.*, p.birth_date, p.sex, p.death_date
  from ep as e left join cp.person as p
    on e.person_id = p.person_id
  where e.discharge_date between &index_start_n and &index_end_n
  order by e.person_id, e.discharge_date;
quit;
%flow(discharge in the index window, idx_win)

/* Death dates are recorded to the month: keep the index only if the recorded
   death date falls after the discharge. */
data idx_alive;
  set idx_win;
  where missing(death_date) or death_date > discharge_date;
run;
%flow(recorded death date after the discharge, idx_alive)

/* 3. Coverage ---------------------------------------------------------------- */
/* Every calendar year overlapping history and follow-up: Part A and B every
   month up to the death month, no HMO month. Part D, same rule, flagged. */
data idx_years;
  set idx_alive(keep=episode_id person_id discharge_date death_date);
  hist_start = discharge_date - &lookback;
  if not missing(death_date) and death_date < discharge_date + &followup
    then fu_end = death_date;
    else fu_end = discharge_date + &followup;
  do cal_year = year(hist_start) to year(fu_end);
    output;
  end;
  keep episode_id person_id death_date cal_year;
run;

proc sql;
  create table yrs as
  select y.episode_id, y.cal_year,
         c.months_part_a, c.months_part_b, c.months_hmo, c.months_part_d,
         case when not missing(y.death_date) and year(y.death_date) = y.cal_year
              then month(y.death_date) else 12 end as expected
  from idx_years as y left join cp.coverage as c
    on y.person_id = c.person_id and y.cal_year = c.year;

  create table cov_ok as
  select episode_id,
         max(missing(months_part_a))                                  as missing_year,
         max(not missing(months_part_a) and months_part_a < expected) as a_short,
         max(not missing(months_part_b) and months_part_b < expected) as b_short,
         max(months_hmo > 0)                                          as hmo,
         min(not missing(months_part_d) and months_part_d >= expected) as part_d_ok
  from yrs
  group by episode_id;
quit;

data cov_ok;
  set cov_ok;
  ab_ok = (not missing_year and not a_short and not b_short and not hmo);
run;

proc sql;
  create table coverage_reasons as
  select count(*)          as index_discharges,
         sum(missing_year) as missing_year,
         sum(a_short)      as part_a_short,
         sum(b_short)      as part_b_short,
         sum(hmo)          as any_hmo_month,
         sum(hmo and not missing_year and not a_short and not b_short) as hmo_only,
         sum(ab_ok)        as eligible
  from cov_ok;

  create table idx_cov as
  select i.*, c.part_d_ok
  from idx_alive as i inner join cov_ok as c
    on i.episode_id = c.episode_id
  where c.ab_ok = 1
  order by i.episode_id;
quit;
%flow(%str(Part A and B every month, no HMO, over history and follow-up), idx_cov)

/* 4. Event dates --------------------------------------------------------------- */
data dm_ip(keep=person_id d) dm_amb(keep=person_id d) amb(keep=person_id d);
  set cp.dx(rename=(start_date=d));
  if setting ne "inpatient" then output amb;               /* contact days */
  if %prefix_cond(code, &dm_prefixes) then do;
    if setting = "inpatient" then output dm_ip;
    else output dm_amb;
  end;
run;

proc sort data=dm_ip  nodupkey; by person_id d; run;
proc sort data=dm_amb nodupkey; by person_id d; run;
proc sort data=amb    nodupkey; by person_id d; run;
proc sort data=cp.rx(keep=person_id dispense_date rename=(dispense_date=d))
          out=rx nodupkey;
  by person_id d;
run;

data prior;
  set ep(keep=person_id discharge_date rename=(discharge_date=d));
run;

/* Number of event dates in [from, to] for each index discharge. */
%macro window_count(events, var, from, to);
  proc sql;
    create table w_&var as
    select q.episode_id, sum(not missing(e.d)) as &var
    from idx_cov as q left join &events as e
      on q.person_id = e.person_id and e.d between &from and &to
    group by q.episode_id
    order by q.episode_id;
  quit;
%mend window_count;

%window_count(dm_ip,  n_dm_inpatient,   q.discharge_date - &lookback, q.discharge_date)
%window_count(dm_amb, n_dm_ambulatory,  q.discharge_date - &lookback, q.discharge_date)
%window_count(prior,  n_prior_episodes, q.discharge_date - &lookback, q.admit_date - 1)
%window_count(amb,    n_contact_7,      q.discharge_date + 1, q.discharge_date + 7)
%window_count(amb,    n_contact_30,     q.discharge_date + 1, q.discharge_date + &followup)
%window_count(rx,     n_disp_7,         q.discharge_date + 1, q.discharge_date + 7)
%window_count(rx,     n_disp_30,        q.discharge_date + 1, q.discharge_date + &followup)

/* 5. Outcomes and covariates ------------------------------------------------------ */
data cohort0;
  merge idx_cov(in=in_idx) w_n_dm_inpatient w_n_dm_ambulatory w_n_prior_episodes
        w_n_contact_7 w_n_contact_30 w_n_disp_7 w_n_disp_30;
  by episode_id;
  if in_idx;
  length age_group $5;

  diabetes_claims = (n_dm_inpatient >= 1 or n_dm_ambulatory >= 2);
  contact_7  = (n_contact_7 > 0);
  contact_30 = (n_contact_30 > 0);
  if part_d_ok = 1 then do;
    dispensing_7  = (n_disp_7 > 0);
    dispensing_30 = (n_disp_30 > 0);
  end;
  else do;
    dispensing_7  = .;
    dispensing_30 = .;
  end;

  /* Readmission: next episode within the follow-up; time censored at the
     recorded death date. */
  days_to_readmit = next_admit_date - discharge_date;
  readmit_30 = (not missing(days_to_readmit) and days_to_readmit <= &followup);
  days_to_death = death_date - discharge_date;
  time_30 = min(ifn(readmit_30, days_to_readmit, &followup),
                coalesce(days_to_death, &followup));
  event_30 = (readmit_30 and days_to_readmit <= time_30);

  age = floor((discharge_date - birth_date) / 365.25);
  if      age <= 64 then age_group = "<65";
  else if age <= 74 then age_group = "65-74";
  else if age <= 84 then age_group = "75-84";
  else                   age_group = "85+";
  index_year = year(discharge_date);
run;

/* CMS chronic-condition flags of the calendar year before the discharge. */
proc sql;
  create table cohort1 as
  select c.*,
         f.alzhdmta as prior_alzhdmta, f.chf      as prior_chf,
         f.chrnkidn as prior_chrnkidn, f.cncr     as prior_cncr,
         f.copd     as prior_copd,     f.depressn as prior_depressn,
         f.diabetes as prior_diabetes, f.ischmcht as prior_ischmcht,
         f.osteoprs as prior_osteoprs, f.ra_oa    as prior_ra_oa,
         f.strketia as prior_strketia
  from cohort0 as c left join cp.flags as f
    on c.person_id = f.person_id and f.year = c.index_year - 1
  order by c.person_id, c.discharge_date;
quit;

data dm_only;
  set cohort1;
  where diabetes_claims = 1;
run;
%flow(diabetes (claims-based definition), dm_only)

/* 6. Output -------------------------------------------------------------------------- */
%let cohort_vars = episode_id person_id sex age age_group index_year
  admit_date discharge_date los_days n_stays n_prior_episodes
  prior_alzhdmta prior_chf prior_chrnkidn prior_cncr prior_copd prior_depressn
  prior_diabetes prior_ischmcht prior_osteoprs prior_ra_oa prior_strketia
  diabetes_claims n_dm_inpatient n_dm_ambulatory part_d_ok
  readmit_30 days_to_readmit time_30 event_30
  contact_7 contact_30 dispensing_7 dispensing_30 death_date;

data cp.cohort;
  retain &cohort_vars;
  set cohort1;
  keep &cohort_vars days_to_death;
run;

options missing=' ';
proc export data=cp.cohort(keep=&cohort_vars)
            outfile="&cohort_dir/cohort_index_sas.csv" dbms=csv replace;
run;
proc export data=flow outfile="&cohort_dir/flow_sas.csv" dbms=csv replace;
run;
options missing='.';

title "Flow of index discharges (SAS)";
proc print data=flow noobs; format n_index n_persons comma12.; run;
title "Reasons for exclusion at the coverage step (SAS)";
proc print data=coverage_reasons noobs; run;
title;
