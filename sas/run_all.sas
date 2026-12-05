/* run_all.sas - SAS port: import the common model, build the cohort, fit the models.

   From the project root, after the R pages 30 to 50 have been rendered:
     mkdir -p data/sas
     sas -sysin sas/run_all.sas -log data/sas/run_all.log -print data/sas/run_all.lst

   From SAS Studio or Enterprise Guide, set the root first:
     %let root = /path/to/Care-Pathways;
     %include "&root/sas/run_all.sas";

   Outputs, next to the R outputs in data/cohort/desynpuf_s1/:
   cohort_index_sas.csv, flow_sas.csv, estimates_sas.csv.
   Then render pipeline/60_sas_check.qmd. */

%global root;
%if %length(&root) = 0 %then %do;
  %let root = %sysget(PWD);
%end;

options source2;  

%include "&root/sas/00_setup.sas";
%include "&root/sas/10_import_cm.sas";
%include "&root/sas/40_cohort.sas";
%include "&root/sas/50_models.sas";
