/ Example analytic for the q-rte chart: running VWAP by UTC trading date and symbol.
/ To run your own calculation, copy this file and replace the body of .analytic.update.
/ Your calculation runs once per message. If your feed sends one row per message at
/ high volume, collect the rows and process them on a timer instead.

/ Load the chart's RTE helper, which provides the .rte functions used below.
system "l /opt/analytic/rte.q";

/ What this calculation keeps between messages: running sum(price * size) and sum(size)
/ by trading date and symbol. Change or remove it to suit your own calculation.
.analytic.state:([trddate:`date$();sym:`symbol$()]notional:`float$();volume:`long$());

/ Your calculation. Takes the input table name and its rows; returns the rows to publish.
/ The rows you return must match the columns of the output table (rt.outputTable).
/ This one reads the input columns ts, sym, price and size. It divides the running sums
/ to get VWAP; it never averages batch VWAPs.
.analytic.update:{[table;rows]
  if[not all `ts`sym`price`size in cols rows;'"Expected columns: ts, sym, price, size"];
  / Ignore nulls, non-finite prices, and non-positive trade sizes.
  rows:select from rows where not null ts,not null sym,not null price,not null size,abs[price]<0w,price>0,size>0;
  if[0=count rows;:([]trddate:`date$();sym:`symbol$();notional:`float$();volume:`long$();vwap:`float$())];
  batch:select notional:sum price*size,volume:sum size by trddate:"d"$ts,sym from rows;
  .analytic.state::.analytic.state+batch;
  update vwap:notional%volume from (key batch),'(.analytic.state key batch)
  };

/ Connect to RT and subscribe to rt.inputTables. For each message, the RTE helper calls
/ .analytic.update with the table name and its rows, and publishes the rows it returns
/ to rt.outputTable. Messages that are not rows for an input table are skipped; the
/ skips are logged when logLevel is DEBUG.
.rte.run[`.analytic.update];
.rte.info "Analytic started";
