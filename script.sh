
#!/bin/bash

#directory paths and their base directory names
declare -A PATHS
PATHS["/interfaces/interface[name=eth0]/state/counters"]="interfacesCounters"
PATHS["/interfaces/interface[name=eth0]/state"]="interfacesState"
PATHS["/interfaces/interface[name=eth1]/state/counters"]="interfacesCounters1"
PATHS["/system/memory/state"]="systemMemoState"
PATHS["/system/cpu/state/usage"]="systemUsage"
PATHS["/routing/protocols/protocol[ospf]/ospf/state"]="routingState"
PATHS["/bgp/neighbors/neighbor[neighbor_address=10.0.0.1]/state"]="bgpState"
PATHS["/system/cpu/state"]="SystemCpuState"
PATHS["/ospf/areas/area[id=0.0.0.0]/state"]="ospfState"
PATHS["/system/disk/state"]="systemDiskState"

#to compare gnmi.txt and cli.txt in a given base folder directory
compare_files_in_directory() {
    local DIR_PATH="$1"

    #check if the path is available in the PATHS mapping
    if [[ ! -v PATHS["$DIR_PATH"] ]]; then
        echo "Error: The path '$DIR_PATH' is not available."
        return
    fi

    #  the base directory according to the entered path
    local BASE_DIR="${PATHS["$DIR_PATH"]}"

    # the paths to gnmi.txt and cli.txt from the folder of the entered path
    GNMI_FILE="$BASE_DIR/gnmi.txt"
    CLI_FILE="$BASE_DIR/cli.txt"
    COMPARISON_REPORT_FILE="$BASE_DIR/comparison_report.txt"
    SHELL_TO_USE="$BASE_DIR/generate_cli_file.sh"

    # check files exist
    if [ ! -f "$GNMI_FILE" ]; then
        echo "Error: gNMI output file '$GNMI_FILE' does not exist in the '$BASE_DIR' directory."
        return
    fi

    if [ ! -f "$CLI_FILE" ]; then
        echo "CLI output file '$CLI_FILE' does not exist in the '$BASE_DIR' directory."

        #  if the directory contains cli1.txt, cli2.txt, ..., clin.txt files then it the gnmi command neads more than 1 cli file to cover the same data
        CLI_FILES=$(ls "$BASE_DIR"/cli[0-9]*.txt 2>/dev/null)

        if [ -z "$CLI_FILES" ]; then
            echo "Error: No cli1.txt, cli2.txt, ..., clin.txt files found in the '$BASE_DIR' directory."
            return
        fi

        # contents of cli1.txt, cli2.txt, ..., clin.txt into cli.txt with a newline after each file to have a file that covers the gnmi output
        for file in $CLI_FILES; do
            cat "$file" >> "$CLI_FILE"
            echo >> "$CLI_FILE" # Add a newline after each file's content
        done
        #executing the commands in one file
        echo "Created '$CLI_FILE' by combining the contents of cli1.txt, cli2.txt, ..., clin.txt with newlines in between."
    else
        echo "CLI output file '$CLI_FILE' already exists."
    fi

    # temp files for normalized outputs
    NORMALIZED_GNMI_FILE="gnmi_normalized.txt"
    NORMALIZED_CLI_FILE="cli_normalized.txt"

    # normalize gNMI output file and CLI output file
    awk '{print tolower($0)}' "$GNMI_FILE" | sed 's/[{}",]//g' | sed 's/^[ \t]*//' | sed 's/[ \t]*$//' | sed '/^$/d' > "$NORMALIZED_GNMI_FILE"
    awk '{print tolower($0)}' "$CLI_FILE" | sed 's/[{}",]//g' | sed 's/^[ \t]*//' | sed 's/[ \t]*$//' | sed '/^$/d' > "$NORMALIZED_CLI_FILE"

    #  func to convert units in CLI file
    convertUnits() {
        awk '
        {
        # split the line on the first colon ":" to take key and value
        colon_pos = index($0, ":")
        key = substr($0, 1, colon_pos - 1)
        value = substr($0, colon_pos + 1)

        value = gensub(/^[ \t]+|[ \t]+$/, "", "g", value)  # Trim spaces from value

        # check invalid decimal structures (e.g., 0.0.0.0)
        if (value ~ /^[0-9]*\.[0-9]*\.[0-9]*\.[0-9]*$/) {
            # skip the line with invalid format (to avoid aproximation and percentage removing for the mac address)
            print key ": " value 
            next
        }

        if (value ~ /kb$/) {
            sub(/kb$/, "", value)
            value = value * 1024
            print key ": " value " (converted from KB to bytes)"
        }

        if (value ~ /g$/) {
            sub(/g$/, "", value)
            value = value * 1000000000
            print key ": " value " (converted from GB to bytes)"
        }

        #  if the decimal part was zero and convert to integer 
        if (value ~ /\./) {
            decimal_part = value - int(value)
            if (decimal_part == 0) {
                value = int(value)
                print key ": " value " (precision removed)"
            }
        }

        if (value ~ /%$/) {
            sub(/%$/, "", value)
            print key ": " value " (converted from percentage)"
        } else {
            print key ": " value
        }
        }
        ' "$1"
    }

    # convert units in CLI file and store the report in a normalized file
    convertUnits "$NORMALIZED_CLI_FILE" > "cli_normalized_converted.txt"

    # normalize and remove extra characters from gNMI file
    awk '
    BEGIN {
        in_array = 0
    }

    {
        if ($0 ~ /: \[/) {
            in_array = 1
            next
        }

        if ($0 ~ /\]/) {
            in_array = 0
            next
        }

        if (in_array == 1) {
            gsub(/^[ \t]*\{/, "")
            gsub(/[ \t]*\},?$/, "")
            gsub(/"/, "")
            gsub(/,/, ", ")
            print
        } else {
            print
        }
    }
    ' "$NORMALIZED_GNMI_FILE" > "gnmi_normalized_converted.txt"

    # extract keys and values into associative arrays
    declare -A gnmi_data cli_data

    while IFS=":" read -r key value; do
        gnmi_data["$key"]="$value"
    done < "gnmi_normalized_converted.txt"

    while IFS=":" read -r key value; do
        cli_data["$key"]="$value"
    done < "cli_normalized_converted.txt"

    # remove COMPARISON_REPORT_FILE if it exists
    if [ -f "$COMPARISON_REPORT_FILE" ]; then
        rm "$COMPARISON_REPORT_FILE"
    fi
    # compare the cleaned files and generate a report
    echo "Comparing gNMI and CLI outputs..." > "$COMPARISON_REPORT_FILE"

    for key in "${!gnmi_data[@]}"; do
        if [[ ! -v cli_data["$key"] ]]; then
            echo "$key appears in the gNMI output but is missing in the CLI output." >> "$COMPARISON_REPORT_FILE"
        elif [[ "${gnmi_data[$key]}" != "${cli_data[$key]}" ]]; then
            echo "$key differs, showing \"${gnmi_data[$key]}\" in gNMI and \"${cli_data[$key]}\" in CLI output." >> "$COMPARISON_REPORT_FILE"
        else
            echo "$key matches." >> "$COMPARISON_REPORT_FILE"
        fi
    done

    for key in "${!cli_data[@]}"; do
        if [[ ! -v gnmi_data["$key"] ]]; then
            echo "$key appears in the CLI output but is missing in the gNMI output." >> "$COMPARISON_REPORT_FILE"
        fi
    done

    # final discrepancies in comparison
    diff -y --suppress-common-lines "gnmi_normalized_converted.txt" "cli_normalized_converted.txt" >> "$COMPARISON_REPORT_FILE"

    # If discrepancies are found
    if [ -s "$COMPARISON_REPORT_FILE" ]; then
        echo "Check '$COMPARISON_REPORT_FILE' for full details."
    fi

    # clean up temp files
    rm "$NORMALIZED_GNMI_FILE" "$NORMALIZED_CLI_FILE" "cli_normalized_converted.txt" "gnmi_normalized_converted.txt"
}

# main loop to ask for directory paths to test more than one for each time running the code
while true; do
    echo "Enter the full path (or type 'exit' to quit):"
    read user_input

    if [[ "$user_input" == "exit" ]]; then
        echo "Exiting the script."
        break
    fi

    compare_files_in_directory "$user_input"
done
