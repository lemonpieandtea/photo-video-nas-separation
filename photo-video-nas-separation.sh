#!/bin/bash

# print_help
#
# description: Print the help message with script usage details
print_help() {
    echo -e "
$(c_yellow_regular NAME)

    photo-video-nas-separation - Parse input directory and copy any selected
    files to the separate directory with the identical structure.

$(c_yellow_regular SYNOPSIS)

    $(c_white_underline photo-video-nas-separation) [-i | --input LOCATION] -o | --output LOCATION
                               -f | --filter FILTER_1,FILTER_2,...
                               [-t | --test] [-d | --debug] [-h | --help]

$(c_yellow_regular DESCRIPTION)

    Script checks input derectory and all sundirectories and move out any files
    that match the pattern to the different directory, but preservs the overall
    file path structure.

$(c_yellow_regular OPTIONS)

    -i, --input LOCATION
        Input location to copy all media files from.

    -o, --output LOCATION
        Output location to store all media files to.

    -f, --filter FILTER_1,FILTER_2,...
        Filter for the selected files. You can use multiple filters using
        comma separated syntax. Filters can have

    -t, --test
        Test mode. No actual changes to the files would be made. Script will
        only print any planned changes. Useful for the test run.

    -d, --debug
        Debug mode. Print all debug information.

    -h, --help
        Print this help message.
"
}

# ctrl_c
#
# description: Handle CTRL+C interruption and exit the script gracefully
ctrl_c() {
    echo
    warn "Script canceled with CTRL+C"
    exit_failure
}

# parse_command_line arguments
#
# description: Parse command-line arguments and set global variables accordingly
parse_command_line() {
    local long_opts="input:,output:,filter:,test,debug,help"
    local short_opts="i:o:f:tdh"
    local getopt_cmd
    getopt_cmd=$(getopt -o ${short_opts} --long "${long_opts}" -q -n $(basename ${0}) -- "${@}")

    if [[ ${?} -ne 0 ]]; then
        error "Getopt failed. Unsupported script arguments present: ${@}"
        print_help
        exit_failure
    fi

    eval set -- "${getopt_cmd}"

    while true; do
        case "${1}" in
            -i|--input) INPUT_LOCATION="${2}";;
            -o|--output) OUTPUT_LOCATION="${2}";;
            -f|--filter) FILTER="${2}";;
            -t|--test) TEST_MODE="true";;
            -d|--debug) SCRIPT_DEBUG="true";;
            -h|--help) print_help; exit 0;;
            --) shift; break;;
        esac
        shift
    done
}

# init_global_variables
#
# description: Initialize global variables with default values if not set
init_global_variables() {
    if [[ ! "${OUTPUT_LOCATION}" ]]; then
        error "Output location is not provided! Exit."
        print_help
        exit_failure
    fi
    [[ ! "${INPUT_LOCATION}" ]] && INPUT_LOCATION="$(pwd)"
    if [[ ! "${FILTER}" ]]; then
        error "Filter is not provided! Exit."
        print_help
        exit_failure
    fi
    [[ ! "${SCRIPT_DEBUG}" ]] && SCRIPT_DEBUG="false"
    [[ ! "${TEST_MODE}" ]] && TEST_MODE="false"

    debug "INPUT_LOCATION: ${INPUT_LOCATION}"
    debug "OUTPUT_LOCATION: ${OUTPUT_LOCATION}"
    debug "FILTER: ${FILTER}"
}

# safe_move_file file destination
#
# description: Safely move a file by copying, verifying integrity, and deleting the original
safe_move_file() {
    local file="${1}"
    local destination="${2}"

    # Check if the destination file already exists
    if [[ -f "${destination}" ]]; then
        local original_sha=$(sha256sum "${file}" | awk '{print $1}')
        local destination_sha=$(sha256sum "${destination}" | awk '{print $1}')

        if [[ "${original_sha}" == "${destination_sha}" ]]; then
            info "Files are identical. Skipping move: '${file}'"
            return
        fi
    fi

    mkdir -p "$(dirname "${destination}")"

    # Use rsync for robust copying
    rsync -a --progress "${file}" "${destination}"

    # Verify the integrity of the copied file
    local original_sha=$(sha256sum "${file}" | awk '{print $1}')
    local copied_sha=$(sha256sum "${destination}" | awk '{print $1}')

    debug "Original SHA256: ${original_sha}"
    debug "Copied SHA256: ${copied_sha}"

    if [[ "${original_sha}" == "${copied_sha}" ]]; then
        rm "${file}"
        info "Moved: '${file}' -> '${destination}'"
    else
        error "SHA256 mismatch! Keeping original: ${file}, delete copy."
        rm "${destination}"
    fi
}

# move_files
#
# description: Sync photos from the desired location to NAS
move_files() {
    # Split FILTER into an array using comma as a delimiter
    IFS=',' read -r -a filter_array <<< "${FILTER}"

    for pattern in "${filter_array[@]}"; do
        debug "Processing pattern: ${pattern}"

        # Find files matching the current pattern and process them
        find "${INPUT_LOCATION}" -type f -name "${pattern}" | while read -r file; do
            debug "Found file: ${file}"

            # Construct the destination path
            local relative_path="${file#${INPUT_LOCATION}/}"
            local destination="${OUTPUT_LOCATION}/${relative_path}"

            debug "relative_path: ${relative_path}"

            if [[ ${TEST_MODE} == "true" ]]; then
                info "[TEST MODE] '${file} -> ${destination}'"
            else
                safe_move_file "${file}" "${destination}"
            fi
        done
    done
}

# main
#
# description: Main script function
main() {
    trap ctrl_c INT
    parse_command_line "${@}"
    init_global_variables

    if [[ ${TEST_MODE} == "true" ]]; then
        warn "Test mode! No actual changes to the files would be made."
    fi

    move_files && exit_success || exit_failure
}

# Script helpers

# color_text color type text
#
# description: Log messages with optional color formatting
#
# Colors:
#   0 - black
#   1 - red
#   2 - green
#   3 - yellow
#   4 - blue
#   5 - purple
#   6 - cyan
#   7 - white
# Font types:
#   0 - regular
#   1 - bold
#   2 - tint
#   3 - italic
#   4 - underline
#   5, 6 - blink
#   7 - inverted
#   8 - ??? (black)
#   9 - cross out
color_text() {
    local color="${1}"
    local type="${2}"
    local text=$(echo "${@}" | cut -d ' ' -f 3-)
    local start_color="\e[0${type};3${color}m"
    local no_color="\e[00;00m"

    echo -en "${start_color}${text}${no_color}"
}

c_green_regular() { color_text 2 0 "${@}"; }
c_red_bold() { color_text 1 1 "${@}"; }
c_red_regular() { color_text 1 0 "${@}"; }
c_white_bold() { color_text 7 1 "${@}"; }
c_white_tint() { color_text 7 2 "${@}"; }
c_white_underline() { color_text 7 4 "${@}"; }
c_yellow_bold() { color_text 3 1 "${@}"; }
c_yellow_regular() { color_text 3 0 "${@}"; }

# log message
#
# description: Log messages with timestamp
log() {
    echo -e $(date '+%H:%M:%S.%3N') "${@}"
}

# debug message
#
# description: Log debug messages if debug mode is enabled
debug() {
    if [[ "${SCRIPT_DEBUG}" == "true" ]]; then
        log $(c_white_tint "D") $(c_white_tint "${@}")
    fi
}

# info message
#
# description: Log informational messages
info() {
    log $(c_white_bold "I") "${@}"
}

# warn message
#
# description: Log warning messages
warn() {
    log $(c_yellow_bold "W") "$(c_yellow_regular ${@})"
}

# error message
#
# description: Log error messages
error() {
    log $(c_red_bold "W") "$(c_red_regular ${@})"
}

# exit_failure
#
# description: Exit the script with a failure message
exit_failure() {
    log $(c_red_regular "Script FAILED ($(date -ud @${SECONDS} +%H:%M:%S))")
    exit 1
}

# exit_success
#
# description: Exit the script with a success message
exit_success() {
    log $(c_green_regular "Script SUCCEEDED ($(date -ud @${SECONDS} +%H:%M:%S))")
    exit 0
}

# Start main
main "${@}"
