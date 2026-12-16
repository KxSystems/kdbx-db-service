/ Run once in the analytic container to publish three deterministic sample trades.
system "l ",(getenv`ANALYTIC_DIR),"/rte.q";
.rte.load[];
sampleId:"sample-",string first 1?0Ng;
sampleParams:.rte.publisherParams[sampleId;"/tmp/",sampleId];
samplePublisher:.rt.pub sampleParams;
sampleRows:([]ts:3#.z.p;sym:`EXAMPLE`EXAMPLE`EXAMPLE;price:100 110 120f;size:10 20 10j);
samplePublisher (`upd;first `$"," vs getenv`RT_INPUT_TABLES;sampleRows);
.rt.pub_flush[sampleParams;samplePublisher];
.rt.pub_stop[sampleParams;`samplePublisher];
-1 "Published three EXAMPLE trades. Expected VWAP: 110.";
exit 0;
