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
