"""
Generate the hidden currencies table from the game's own data.

Currencies the client files under the "Hidden" CurrencyCategory (ID 142) are the
ones Blizzard keeps out of the currency UI -- tracking/bookkeeping currencies
that should not produce loot feed rows. This reads the retail CurrencyTypes
table from wago.tools and emits every currency in that category as a Lua table
with the currency ID as key and "true" as value. The currency name is included
as a comment on each line for reference. The keys are sorted in descending
order so the highest IDs (i.e. likely most current/recent) are at the top.

Currencies in `ignored_currencies` are emitted as "false": they are filed under
Hidden but should still appear in the feed.

Retail only. Other flavors are tracked separately.

Usage:
    uv run .scripts/get_hidden_currencies.py [path/to/HiddenCurrencies.lua]

With a path, the content between the START/END_GENERATED_CONTENT markers in that
file is replaced; without one, the table is printed to stdout.
"""

import csv
import io
import sys
from dataclasses import dataclass
from typing import Dict, List

from wago_lookup import BASE, _fetch

HIDDEN_CATEGORY_ID = 142  # CurrencyCategory "Hidden"
CURRENCY_TYPES_URL = f"{BASE}/db2/CurrencyTypes/csv"
# CurrencyCategory 142 held 534 currencies when this was written. A result far
# below that means a truncated or error response, not a real change in the data.
MIN_HIDDEN_CURRENCIES = 400
REQUIRED_COLUMNS = ("ID", "Name_lang", "CategoryID")


@dataclass
class HiddenCurrency:
    currency_id: int
    name: str
    value: bool


# Filed under the Hidden category, but should still show in the feed.
ignored_currencies = [
    3278,
    3160,
    3159,
    3158,
    3157,
    3156,
    3155,
    3154,
    3153,
    3152,
    3151,
    3150,
    2795,
    2794,
    2793,
    2792,
    2791,
    2790,
    2789,
    2788,
    2787,
    2786,
    2785,
]


def parse_hidden_currencies(raw: bytes) -> Dict[int, HiddenCurrency]:
    reader = csv.DictReader(io.StringIO(raw.decode("utf-8")))
    missing = [c for c in REQUIRED_COLUMNS if c not in (reader.fieldnames or [])]
    if missing:
        raise RuntimeError(
            f"CurrencyTypes CSV is missing columns {missing}; "
            f"got {reader.fieldnames!r} -- the response is not the expected table"
        )

    hidden_currencies: Dict[int, HiddenCurrency] = {}
    for row in reader:
        if int(row["CategoryID"]) != HIDDEN_CATEGORY_ID:
            continue
        currency_id = int(row["ID"])
        hidden_currencies[currency_id] = HiddenCurrency(
            currency_id=currency_id,
            name=" ".join(row["Name_lang"].split()),
            value=currency_id not in ignored_currencies,
        )

    if len(hidden_currencies) < MIN_HIDDEN_CURRENCIES:
        raise RuntimeError(
            f"Only {len(hidden_currencies)} currencies in category {HIDDEN_CATEGORY_ID}, "
            f"expected at least {MIN_HIDDEN_CURRENCIES} -- the response looks truncated, "
            "or the Hidden category ID changed"
        )
    return hidden_currencies


def get_hidden_currencies() -> Dict[int, HiddenCurrency]:
    return parse_hidden_currencies(_fetch(CURRENCY_TYPES_URL))


def render_lua(hidden_currencies: Dict[int, HiddenCurrency]) -> str:
    lines: List[str] = ["G_RLF.hiddenCurrencies = {"]
    for currency_id in sorted(hidden_currencies, reverse=True):
        entry = hidden_currencies[currency_id]
        value = "true" if entry.value else "false"
        lines.append(f"\t[{currency_id}] = {value}, -- {entry.name}")
    lines.append("}")
    return "\n".join(lines) + "\n"


def splice_generated_content(contents: str, lua_contents: str) -> str:
    start_marker = "-- START_GENERATED_CONTENT\n"
    end_marker = "-- END_GENERATED_CONTENT\n"
    start_index = contents.find(start_marker)
    end_index = contents.find(end_marker)
    if start_index == -1 or end_index == -1:
        raise ValueError("Could not find the generated content markers in the Lua file")
    return (
        contents[: start_index + len(start_marker)]
        + lua_contents
        + contents[end_index:]
    )


if __name__ == "__main__":
    lua_filepath = sys.argv[1] if len(sys.argv) > 1 else None
    lua_contents = render_lua(get_hidden_currencies())

    if lua_filepath:
        with open(lua_filepath, "r") as f:
            contents = f.read()
        with open(lua_filepath, "w") as f:
            f.write(splice_generated_content(contents, lua_contents))
    else:
        print(lua_contents)

    sys.exit(0)
