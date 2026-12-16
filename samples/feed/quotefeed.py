from rtpy import rt_helper
from datetime import datetime, timezone
from random import random, choice, randint
import pykx as kx
import time
import os

print("Starting feed...", flush=True)

# Symbols and opening prices from the datagen master table (samples/data/master.csv)
symlist = {'AAPL': 255.44, 'MSFT': 520.33, 'IBM': 286.00}
# Exchange codes from the datagen exnames table: N is NYSE, P is NYSE Arca, Q is NASDAQ
exchanges = ['N', 'P', 'Q']

cfg_path = 'file://' + os.path.dirname(os.path.realpath(__file__)) + '/rtconfig.json'
params = rt_helper.RTParams(config_url=cfg_path, console_log_level='error')
h, status_code = rt_helper.start(params)
print("Feed started; publishing to quote. Press Ctrl+C to stop.", flush=True)

published = 0
while True:
    for sym in symlist:
        mid = round(symlist[sym] + choice([-1, 1]) * random() / 10, 2)
        spread = round(random() / 10, 2)
        quote = [{'sym': sym,
                  'time': datetime.now(timezone.utc),
                  'bid': round(mid - spread / 2, 2),
                  'ask': round(mid + spread / 2, 2),
                  'bsize': randint(10, 99),
                  'asize': randint(10, 99),
                  # mode is a char column, so publish a q char
                  'mode': kx.CharAtom('R'),
                  # A Python str publishes as a symbol, the type of the sym and ex columns
                  'ex': choice(exchanges)}]
        symlist[sym] = mid
        rt_helper.insert(h, 'quote', kx.toq(quote))
        published += len(quote)
    if published % 30 == 0:
        print(f"Published {published} rows to quote.", flush=True)
    time.sleep(1)
