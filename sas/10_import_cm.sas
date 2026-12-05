/* 10_import_cm.sas - common-model tables (written by the R adapter) into the
   SAS library CP. Only the columns used by the cohort are kept. */

%read_csv(path=&cm_dir/cm_person.csv.gz, out=cp.person,
  header=%str(person_id,birth_date,sex,death_date,first_year,last_year),
  length=person_id $16 sex $1,
  input=person_id $ birth_date :yymmdd10. sex $ death_date :yymmdd10. first_year last_year,
  keep=person_id birth_date sex death_date,
  dates=birth_date death_date)

%read_csv(path=&cm_dir/cm_coverage.csv.gz, out=cp.coverage,
  header=%str(person_id,year,months_part_a,months_part_b,months_hmo,months_part_d),
  length=person_id $16,
  input=person_id $ year months_part_a months_part_b months_hmo months_part_d,
  keep=person_id year months_part_a months_part_b months_hmo months_part_d)

%read_csv(path=&cm_dir/cm_stay.csv.gz, out=cp.stay,
  header=%str(stay_id,person_id,setting,admit_date,discharge_date,los_days,n_segments,discharge_from_thru,drg_code,utilization_days),
  length=stay_id $24 person_id $16 setting $10 discharge_from_thru $5 drg_code $5,
  input=stay_id $ person_id $ setting $ admit_date :yymmdd10. discharge_date :yymmdd10.
        los_days n_segments discharge_from_thru $ drg_code $ utilization_days,
  keep=stay_id person_id admit_date discharge_date,
  dates=admit_date discharge_date)

proc datasets lib=cp nolist nowarn;
  delete dx;
quit;

%macro read_dx;
  %local i part;
  %do i = 1 %to 4;
    %let part = %scan(inpatient outpatient carrier-A carrier-B, &i, %str( ));
    %read_csv(path=&cm_dir/cm_diagnosis/part-&part..csv.gz, out=work._dx,
      header=%str(person_id,event_id,setting,start_date,end_date,code,code_system,dx_role,position,source_var),
      length=person_id $16 event_id $40 setting $10 code $8 code_system $8 dx_role $9 source_var $24,
      input=person_id $ event_id $ setting $ start_date :yymmdd10. end_date :yymmdd10.
            code $ code_system $ dx_role $ position source_var $,
      keep=person_id setting start_date code,
      dates=start_date)
    proc append base=cp.dx data=work._dx;
    run;
  %end;
%mend read_dx;
%read_dx

%read_csv(path=&cm_dir/cm_dispensing.csv.gz, out=cp.rx,
  header=%str(dispensing_id,person_id,dispense_date,drug_code,code_system,days_supply,quantity),
  length=dispensing_id $24 person_id $16 drug_code $11 code_system $8,
  input=dispensing_id $ person_id $ dispense_date :yymmdd10. drug_code $ code_system $
        days_supply quantity,
  keep=person_id dispense_date,
  dates=dispense_date)

%read_csv(path=&cm_dir/src_desynpuf_chronic_flags.csv.gz, out=cp.flags,
  header=%str(person_id,year,alzhdmta,chf,chrnkidn,cncr,copd,depressn,diabetes,ischmcht,osteoprs,ra_oa,strketia),
  length=person_id $16,
  input=person_id $ year alzhdmta chf chrnkidn cncr copd depressn diabetes ischmcht
        osteoprs ra_oa strketia,
  keep=person_id year alzhdmta chf chrnkidn cncr copd depressn diabetes ischmcht
       osteoprs ra_oa strketia)
