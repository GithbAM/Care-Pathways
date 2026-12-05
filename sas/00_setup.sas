/* 00_setup.sas - paths, parameters and macros shared by the SAS port.
   Requires SAS 9.4M5 or later (gzip filerefs, %IF in open code) and SAS/STAT.
 */

options mprint nofmterr dlcreatedir;

%let cm_dir     = &root/data/cm/desynpuf_s1;
%let cohort_dir = &root/data/cohort/desynpuf_s1;
libname cp "&root/data/sas";

%let index_start = 2009-01-01;   /* first index discharge                       */
%let index_end   = 2010-12-01;   /* last index discharge                        */
%let lookback    = 365;          /* days of history before discharge            */
%let followup    = 30;           /* days of follow-up after discharge           */
%let gap         = 1;            /* transfer gap: stay continues the episode    */
%let dm_prefixes = 250;          /* ICD-9-CM prefixes, space-separated          */
%let landmark    = 7;            /* landmark day for the models                 */

%let index_start_n = %sysfunc(inputn(&index_start, yymmdd10.));
%let index_end_n   = %sysfunc(inputn(&index_end, yymmdd10.));

%macro read_csv(path=, out=, header=, length=, input=, keep=, dates=);
  filename _src zip "&path" gzip;
  data &out(keep=&keep);
    infile _src dsd truncover lrecl=32767;
    length &length;
    input @;
    if _n_ = 1 then do;
      if strip(_infile_) ne "&header" then do;
        put "ERROR: unexpected header in &path";
        put "ERROR- found:    " _infile_;
        put "ERROR- expected: &header";
        abort cancel;
      end;
      delete;
    end;
    input &input;
    %if %length(&dates) %then %do;
      format &dates yymmdd10.;
    %end;
  run;
  filename _src clear;
%mend read_csv;

/* (var =: "p1" or var =: "p2" ...) for a space-separated list of prefixes. */
%macro prefix_cond(var, prefixes);
  %local i;
  (%do i = 1 %to %sysfunc(countw(&prefixes, %str( )));
     %if &i > 1 %then or;
     &var =: "%scan(&prefixes, &i, %str( ))"
   %end;)
%mend prefix_cond;

/* Append one step to the flow table: index discharges and distinct persons. */
%macro flow(step, data);
  proc sql noprint;
    insert into flow
      select "&step", count(*), count(distinct person_id) from &data;
  quit;
%mend flow;
