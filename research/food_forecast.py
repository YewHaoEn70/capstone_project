"""Compare next-month Food & Drinks forecasts using one student's daily totals.

Usage: python3 research/food_forecast.py food.csv 2026-08 2026-11
The inclusive month range must contain only fully tracked, completed months.
CSV columns: date (YYYY/MM/DD or YYYY-MM-DD), amount_rm (net Food & Drinks spending).
Within the declared period an omitted day means zero spending.
"""

import argparse
import csv
from calendar import monthrange
from collections import defaultdict
from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_UP


def month_start(value):
    return date.fromisoformat(value + "-01")


def next_month(start):
    return start + timedelta(days=monthrange(start.year, start.month)[1])


def month_days(start):
    for offset in range(monthrange(start.year, start.month)[1]):
        yield start + timedelta(days=offset)


def evaluate(daily, start, end):
    errors = [[], []]
    sums = [0] * 7
    counts = [0] * 7
    previous = None
    month = start
    print("Month     Actual RM   Last month RM   Weekday estimate RM")
    while month <= end:
        days = list(month_days(month))
        actual = sum(daily.get(day, 0) for day in days)
        if previous is not None:
            # Learn a typical Monday, Tuesday, etc. from earlier months only.
            estimate = sum(Decimal(sums[d.weekday()]) / counts[d.weekday()] for d in days)
            estimate = int(estimate.to_integral_value(rounding=ROUND_HALF_UP))
            for bucket, predicted in zip(errors, (previous, estimate)):
                bucket.append(abs(predicted - actual))
            print(f"{month:%Y-%m} {actual / 100:11.2f} {previous / 100:15.2f} {estimate / 100:21.2f}")
        for day in days:
            sums[day.weekday()] += daily.get(day, 0)
            counts[day.weekday()] += 1
        previous = actual
        month = next_month(month)
    for name, bucket in zip(("Last month", "Weekday estimate"), errors):
        print(f"{name} mean absolute error ({len(bucket)} months): RM{sum(bucket) / len(bucket) / 100:.2f}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("csv_file")
    parser.add_argument("first_month", type=month_start)
    parser.add_argument("last_month", type=month_start)
    args = parser.parse_args()
    if args.first_month >= args.last_month or args.last_month >= date.today().replace(day=1):
        parser.error("Choose at least two consecutive completed months.")
    daily = defaultdict(int)
    with open(args.csv_file, newline="", encoding="utf-8-sig") as source:
        reader = csv.DictReader(source)
        if not {"date", "amount_rm"}.issubset(reader.fieldnames or []):
            parser.error("CSV needs date and amount_rm columns.")
        for row in reader:
            day = date.fromisoformat(row["date"].strip().replace("/", "-"))
            if args.first_month <= day < next_month(args.last_month):
                sen = Decimal(row["amount_rm"]) * 100
                if not sen.is_finite() or sen != sen.to_integral_value():
                    parser.error(f"Invalid RM amount on row {reader.line_num}.")
                daily[day] += int(sen)
    if not daily:
        parser.error("No food spending rows in the chosen period.")
    evaluate(daily, args.first_month, args.last_month)


if __name__ == "__main__":
    main()
