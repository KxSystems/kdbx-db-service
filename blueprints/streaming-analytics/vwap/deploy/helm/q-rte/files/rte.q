/ RTE helper for the q-rte chart: a small adapter over the KX RT q client (rt.qpk).
/ API reference: https://code.kx.com/insights/1.18/microservices/rt/sdks/rt-qpk.html

.rte.env:{[name;fallback]v:trim getenv name;$[count v;v;fallback]};
.rte.endpoints:{[name] {":",x} each "," vs .rte.env[name;""]};

/ Logging for your q code: .rte.debug, .rte.info, .rte.warn and .rte.error each take one message.
/ ANALYTIC_LOG_LEVEL sets the lowest level written. WARN and ERROR go to stderr.
.rte.levels:`DEBUG`INFO`WARN`ERROR;
.rte.logLevel:{[level]$[level in .rte.levels;level;`INFO]}[`$upper .rte.env[`ANALYTIC_LOG_LEVEL;"INFO"]];
.rte.log:{[level;message]
  if[(.rte.levels?level)<.rte.levels?.rte.logLevel;:(::)];
  handle:$[level in `WARN`ERROR;-2;-1];
  handle (string .z.p)," ",(string level)," ",$[10h=type message;message;.Q.s1 message];
  };
.rte.debug:.rte.log[`DEBUG];
.rte.info:.rte.log[`INFO];
.rte.warn:.rte.log[`WARN];
.rte.error:.rte.log[`ERROR];

/ The input and output streams default to RT_STREAM.
.rte.stream:{[name].rte.env[name;.rte.env[`RT_STREAM;"data"]]};
.rte.load:{[]
  previous:system "cd";
  system "cd ",.rte.env[`RT_QPK_DIR;"/opt/kx/app/rt"];
  system "l startq.q";
  system "cd ",previous;
  };

.rte.publisherParams:{[id;path]
  `path`stream`publisher_id`cluster!(path;.rte.stream`RT_OUTPUT_STREAM;id;.rte.endpoints`RT_PUBLISH_ENDPOINTS)
  };

/ .rte.publish[table;rows] publishes rows to a table. .rte.run calls it with the output table.
.rte.publish:{[table;rows].rte.publisher (`upd;table;rows)};

.rte.stop:{[code]
  .rte.subscription::();
  .[.rt.pub_flush;(.rte.params;.rte.publisher);{[e] -1 "RT flush failed: ",.Q.s1 e}];
  .[.rt.pub_stop;(.rte.params;`.rte.publisher);{[e] -1 "RT stop failed: ",.Q.s1 e}];
  code
  };

/ .rte.start[callback] subscribes to the input tables and calls callback[message;position] for each
/ message. Use it instead of .rte.run to handle each message yourself. It sets .rte.inputs and .rte.output.
.rte.start:{[callback]
  inputs:.rte.env[`RT_INPUT_TABLES;""];
  output:.rte.env[`RT_OUTPUT_TABLE;""];
  if[(0=count inputs)or 0=count output;'"Set RT_INPUT_TABLES and RT_OUTPUT_TABLE"];
  .rte.inputs::`$"," vs inputs;
  .rte.output::`$output;
  if[.rte.output in .rte.inputs;'"Output table must not be an input table"];
  .rte.load[];
  .rte.params::.rte.publisherParams[.rte.env[`RT_PUBLISHER_ID;"custom-analytic"];.rte.env[`RT_LOG_PATH;"/var/lib/rt"]];
  .rte.publisher::.rt.pub .rte.params;
  position:$["latest"~.rte.env[`RT_START_POSITION;"beginning"];`latest;0];
  / Keep the filtered subscription handle alive for the lifetime of this process.
  .rte.subscription::.rt.sub `stream`cluster`position`callback`filter!(
    .rte.stream`RT_INPUT_STREAM;
    .rte.endpoints`RT_SUB_ENDPOINTS;
    position;
    callback;
    "," sv string each .rte.inputs);
  .z.exit:.rte.stop;
  -1 "[analytic] subscribed to ",("," sv string each .rte.inputs),"; output ",string .rte.output;
  };

/ .rte.run is the simple way to use this helper: give it your calculation and it does the rest.
/ It subscribes with .rte.start. For each data message it calls calc[table;rows] and
/ publishes the rows that calc returns to the output table. calc is a function or its name.
/ A data message is (label;table;rows), where the label is normally upd or .b.
/ Anything else is skipped. Skipped messages are logged when ANALYTIC_LOG_LEVEL is DEBUG.
.rte.skip:{[reason]
  .rte.debug "Skipped a message: ",reason;
  };

.rte.onMessage:{[message;position]
  if[0h<>type message;:.rte.skip "not a list"];
  if[3<>count message;:.rte.skip "not three items"];
  if[not (first message) in `upd`.b;:.rte.skip "label is not upd or .b"];
  if[not (message 1) in .rte.inputs;:.rte.skip "not an input table"];
  if[98h<>type message 2;:.rte.skip "rows are not a table"];
  output:value (.rte.calc;message 1;message 2);
  if[count output;.rte.publish[.rte.output;output]];
  };

.rte.run:{[calc]
  .rte.calc::calc;
  .rte.start[`.rte.onMessage];
  };
