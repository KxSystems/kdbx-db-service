//dnc
//
// api.cancor.config.q
// Copyright (c) 2026 Kx Systems Inc
//
// @overview
// Contains configuration for Cancellations/Corrections functionality
//
// @end

//Cancellations/Corrections configuration
//Table/column settings for cancellations/corrections
.api.cfg.cancorSettings:flip `table`canCorTable`columnsToMatchCancelsTo`columnsToMatchCorrectionsTo`columnsToCorrectWith ! flip (
 (`Trade;        `CanCor;    `eventTimestamp`instrumentID`price`volume!`eventTimestamp`instrumentID`origPrice`origVolume;      `eventTimestamp`instrumentID`price`volume!`eventTimestamp`instrumentID`origPrice`origVolume;       `price`volume!`newPrice`newVolume);
 (`FITrade;      `CanCor;    `eventTimestamp`sequenceNumber`volume!`eventTimestamp`origSequenceNumber`origVolume;          `eventTimestamp`instrumentID`executionID!`eventTimestamp`instrumentID`origexecutionID;       (enlist `volume)!(enlist `newVolume))
 );

//Cancellations/Corrections configurable backscan period - default 7 days
.api.cfg.cancorLookupBackscanPeriod:$[count cancorPrd:getenv `FSI_CANCOR_LOOKUP_PERIOD; "J"$cancorPrd; 7j];

//Cancellations/Corrections map tick_status column to canCorType column
.api.cfg.cancorMap:(10i;11i)!(`cancel`correction);
