# Linux Shell Network Comparison Tool

## Description
A Linux shell-based tool for comparing gNMI telemetry outputs with CLI command outputs for network devices.

The project validates consistency between both data sources and helps detect mismatches, missing values, and formatting differences.

## Features
- Compare gNMI and CLI outputs
- Normalize and clean data before comparison
- Detect missing or inconsistent values
- Generate detailed comparison reports
- Merge multiple CLI files automatically when needed

## Technologies Used
- Bash
- Linux
- Networking concepts
- gNMI telemetry
- CLI output processing

## Example Use Cases
The project compares values related to:
- Interface state
- Interface counters
- CPU usage
- Memory state
- Disk state
- BGP state
- OSPF state

## How to Run
1. Open terminal
2. Navigate to the project folder
3. Run the script:
   bash script_name.sh
4. Enter the required path when prompted

## Notes
This project was developed as part of a university course.
