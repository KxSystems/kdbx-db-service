/ gen_sample_data.q - writes the DB Service sample data from the KDB-X datagen module.
/ Run it through gen_sample_data.py, which adds the gzip and Parquet steps:
/   q gen_sample_data.q <temporary directory> <output directory>
/ Requires the datagen module 2.2.0 or later: https://github.com/KxSystems/datagen

/ Three consecutive trading days. Each quote sample file holds a different day, so importing
/ more than one of them into the same table never duplicates rows.
DATES: 2026.03.02 2026.03.03 2026.03.04;

/ Converts symbol columns enumerated against the database sym file back to plain symbols.
unenum: {[data]
  c: where (type each flip data) within 20 76h;
  ![data; (); 0b; c ! value ,/: c]
  };

/ Reads one date partition of a table from the generated database.
readPartition: {[hdb; d; tbl]
  `sym set get .Q.dd[hdb; `sym];
  unenum get .Q.dd[hdb; (d; tbl; `)]
  };

/ Timestamp text with a dashed date: 2026.03.02D09:30:00.000000000 -> 2026-03-02D09:30:00.000000000
isoTime: {@[; 4 7; :; "-"] each string x};

writeCsv: {[path; data] hsym[`$path] 0: csv 0: data};

/ Generates the capital markets database under tmp, then writes the sample files.
/ tmp and out are directory paths (strings).
generate: {[tmp; out]
  capmkts: use `kx.datagen.capmkts;
  hdb: hsym `$tmp, "/hdb";
  / timetype `timestamp stores the date and time together in the time column, as DB Service requires
  / quotesPerTrade 3 (the datagen default is 10) keeps each quote file to about 150,000 rows
  capmkts[`buildPersistedDB][hdb; ([start: first DATES; end: last DATES; timetype: `timestamp; tbls: `trade`quote; quotesPerTrade: 3])];
  quote: readPartition[hdb; ; `quote] each DATES;
  trade: readPartition[hdb; first DATES; `trade];

  / quote.csv: the first day, as delimited text (the caller gzips it)
  writeCsv[out, "/quote.csv"; update time: isoTime time from quote 0];

  / quote_day2.csv: the second day, as delimited text in tmp (the caller converts it to Parquet)
  writeCsv[tmp, "/quote_day2.csv"; update time: isoTime time from quote 1];

  / quote: the third day, as a compressed q-binary table
  (hsym[`$out, "/quote"]; 17; 2; 6) set quote 2;

  / trade.csv: the kdb+ tick layout, with a date column and a time-of-day (timespan) column
  writeCsv[out, "/trade.csv"; select date: `date$time, sym, time: `timespan$time, price, size, stop, cond, ex from 100 sublist `time xasc trade];

  / master.csv: the reference data
  writeCsv[out, "/master.csv"; get .Q.dd[hdb; `master]];
  };

/ Entry point: reads the two directory paths from the command line.
run: {[]
  if[2 > count .z.x; -2 "usage: q gen_sample_data.q <temporary directory> <output directory>"; exit 2];
  system "S -314159";  / fixed random seed, so regenerating gives the same files
  generate . 2 # .z.x;
  };

@[run; ::; {-2 "gen_sample_data.q failed: ", $[10h = type x; x; .Q.s1 x]; exit 1}];
exit 0;
