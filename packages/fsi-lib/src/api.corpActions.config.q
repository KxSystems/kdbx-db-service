//dnc
// api.corpActions.config.q
// Copyright (c) 2026 Kx Systems Inc
//
// @namespace
// @overview
// Corporate Actions configuration
//
// @end

//Mapping of API query applyCorpActions options to reference data corporate action values
//
.api.corpActions.map:(!) . flip (
        (`cashDividend;         `CASH_DIVIDEND);
        (`split;                `SPLIT);
        (`spinoff;              `SPINOFF);
        (`stockDividend;        `STOCK_DIVIDEND);
        (`securitySplice;       `SECURITY_SPLICE)
        );

//Price and size fields to apply corporate actions adjustments to by default for given table
//
.api.corpActions.tableFields:1!flip `name`adjustPrice`adjustSize ! flip (
                  //
                  (`Trade          ;enlist `price;enlist `size);
                  (`Quote          ;`ask`bid     ;`ask_volume`bid_volume)
    );
