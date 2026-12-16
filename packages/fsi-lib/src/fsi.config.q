//dnc
//
// fsi.config.q
// Copyright (c) 2025 Kx Systems Inc
//
// @overview
// Contains configuration for fsi-lib
//
// @end


//Specifying id column for various tables
if[not `IdCols in key .api.cfg;
    .api.cfg.IdCols:flip `table`idCol ! flip (
        (`Quote;                `instrumentID);
        (`Trade;                `instrumentID);
        (`Order;                `instrumentID);
        (`CanCor;               `instrumentID);
        (`CorpActions;          `caType);
        (`Depth;                `instrumentID);
        (`DividendRecord;       `instrumentID);
        (`Instrument;           `instrumentID);
        (`OpenClose;            `instrumentID);
        (`Exchange;             `exchangeID)
        );
    ];

//When a time column that is not the default partition column is used, the number of day's partitions either side of the provided window that are checked
if[not `timeColQueryBuffer in key .api.cfg;
    .api.cfg.timeColQueryBuffer:7 / Number of days
    ];

//Named analytics for use with getStats
.tbls.cfg.analyticsInit:flip `tableName`analytic`clause! flip (
                (`Trade;`VWAP;(wavg;`volume;`price));
                (`Trade;`turnover;(sum;(*;`price;`volume)));
                (`Trade;`TWAP;(%;(sum;(enlist;(first;`price);(max;(max;`price));(min;(min;`price));(last;`price)));4))
                );

//List of tables to save bar aggregations for
.fsi.bar.tables:(
        `Trade;
        `Quote
        );

//Table of bar aggregations
.fsi.bar.analytics:flip `tableName`analytic`clause! flip (
        (`Trade;        `tradeCount;            (count;`i));
        (`Quote;        `quoteCount;            (count;`i));
        (`Quote;        `avgSpread;             (avg;(-;`askPrice;`bidPrice)))
        );

.fsi.bar.dayTableFunctions:()!();
.fsi.bar.dayTableFunctions[`]:()!();

.fsi.bar.dayTableFunctions[`Quote]:`quoteCount`avgAskPrice`avgBidPrice`avgAskSize`avgBidSize!(
  (sum;`quoteCount);
  (%;(sum;`sumAskPrice);(sum;`quoteCount));
  (%;(sum;`sumBidPrice);(sum;`quoteCount));
  (%;(sum;`sumAskSize);(sum;`quoteCount));
  (%;(sum;`sumBidSize);(sum;`quoteCount))
 );

.fsi.bar.dayTableFunctions[`Trade]:`tradeCount`avgVolume`VWAP`avgPrice`turnover`TWAP!(
  (sum;`tradeCount);
  (%;(sum;`sumVolume);(sum;`tradeCount));
  (%;(sum;`turnover);(sum;`sumVolume));
  (%;(sum;`sumPrice);(sum;`tradeCount));
  (sum;`turnover);
  (%;(sum;(enlist;(first;`firstPrice);(max;`maxPrice);(min;`minPrice);(last;`lastPrice)));4)
 );

//define empty .fsi.bar.queries dictionary for any customised analytics for use with getBars
.fsi.bar.queries:()!();
.fsi.bar.queries[`]:()!();
