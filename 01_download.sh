#!/bin/bash
# Download NYC 311 requests created in 2025 (NYC open data)
# One curl request per day since bigger requests time out. Then, combine the days into one CSV.

URL="https://data.cityofnewyork.us/resource/erm2-nwe9.csv"
COLS="unique_key,created_date,closed_date,status,agency,complaint_type,descriptor,location_type,address_type,incident_zip,borough,open_data_channel_type"

mkdir -p data/days

# Save when we pulled the data (first time only) for the unclosed-request logic
if [ ! -e data/pull_date.txt ]; then
    date -u +%Y-%m-%dT%H:%M:%S > data/pull_date.txt
fi

# Download one day into data/days/YYYY-MM-DD.csv, retry if the API errors
get_day() {
    day=$1
    next=$(date -d "$day + 1 day" +%F)
    file=data/days/$day.csv
    for try in 1 2 3 4 5; do
        curl -s -G "$URL" \
            --data-urlencode "\$select=$COLS" \
            --data-urlencode "\$where=created_date >= '${day}T00:00:00' AND created_date < '${next}T00:00:00'" \
            --data-urlencode "\$limit=50000" \
            -o $file.tmp
        # good response is a CSV whose first line has column names; errors are JSON
        if head -n 1 $file.tmp | grep -q unique_key; then
            mv $file.tmp $file
            echo "$day: $(($(wc -l < $file) - 1)) rows"
            return
        fi
        sleep $((try*10))
    done
    rm -f $file.tmp
    echo "$day: FAILED"
}

# loop over 2025, 5 downloads at a time
for i in $(seq 0 364); do
    day=$(date -d "2025-01-01 + $i days" +%F)
    if [ ! -e data/days/$day.csv ]; then
        get_day $day &
    fi
    if [ $((i % 5)) -eq 4 ]; then
        wait
    fi
done
wait

# Stop if any day fails, so we never combine an incomplete year
done_days=$(ls data/days/*.csv | wc -l)
if [ $done_days -lt 365 ]; then
    echo "Only $done_days of 365 days downloaded. Run the script again to get the rest."
    exit 1
fi

# Combine: header from the first file, then every file without its header
head -n 1 $(ls data/days/*.csv | head -n 1) > data/nyc311_2025.csv
for f in data/days/*.csv; do
    tail -n +2 $f >> data/nyc311_2025.csv
done

echo "Total rows: $(($(wc -l < data/nyc311_2025.csv) - 1))"
ls -lh data/nyc311_2025.csv