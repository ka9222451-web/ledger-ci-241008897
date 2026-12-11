#!/usr/bin/env bash

failures=0

check_structure() {
    echo "===== Phase 1: Structure ====="

    local dir
    local start=$failures

    for dir in batches scripts tests/sample_batches; do
        if [[ ! -d "$dir" ]]; then
            echo "[FAIL] Missing directory: $dir"
            ((failures++))
        fi
    done

    if [[ ! -f tests/expected_output.txt ]]; then
        echo "[FAIL] Missing expected_output.txt"
        ((failures++))
    fi

    if (( failures == start )); then
        echo "[PASS] Repository structure"
    fi
}

check_scripts() {
    echo "===== Phase 2: Script Hygiene & Syntax ====="

    local script first_line
    local start=$failures
    local files=(scripts/*.sh)

    if (( ${#files[@]} == 0 )); then
        echo "[FAIL] No Bash scripts found"
        ((failures++))
    fi

    for script in "${files[@]}"; do

        first_line=$(head -n 1 "$script")

        if [[ "$first_line" != '#!/usr/bin/env bash' && "$first_line" != '#!/bin/bash' ]]; then
            echo "[FAIL] Invalid shebang: $script"
            ((failures++))
        fi

        if [[ ! -x "$script" ]]; then
            echo "[FAIL] Script not executable: $script"
            ((failures++))
        fi

        if ! bash -n "$script"; then
            echo "[FAIL] Syntax error: $script"
            ((failures++))
        fi

    done

    if (( failures == start )); then
        echo "[PASS] Script hygiene and syntax"
    fi
}

check_secrets() {
    echo "===== Phase 3: Secret Scan ====="

    local scan_status

    grep -rnE --exclude="check_ledger.sh" \
        'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/

    scan_status=$?

    if (( scan_status == 0 )); then
        echo "[FAIL] Secret detected"
        ((failures++))
    elif (( scan_status == 1 )); then
        echo "[PASS] No secrets found"
    else
        echo "[FAIL] Secret scan error"
        ((failures++))
    fi
}

check_batches() {
    echo "===== Phase 4: CSV Schema Validation ====="

    local filepath tx_id category status amount extra
    local row line_number commas
    local start=$failures
    local files=(batches/*.csv)

    if (( ${#files[@]} == 0 )); then
        echo "[FAIL] No CSV files found"
        ((failures++))
    fi

    for filepath in "${files[@]}"; do

        if [[ ! -s "$filepath" ]]; then
            echo "[FAIL] Empty CSV file: $filepath"
            ((failures++))
            continue
        fi

        line_number=0

        while IFS= read -r row || [[ -n "$row" ]]; do

            ((line_number++))

            IFS=, read -r tx_id category status amount extra <<< "$row"
            commas="${row//[^,]/}"

            if [[ ${#commas} -ne 3 || -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "[FAIL] Invalid columns: $filepath:$line_number"
                ((failures++))
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "[FAIL] Invalid status: $filepath:$line_number"
                ((failures++))
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ || ! "$amount" =~ [1-9] ]]; then
                echo "[FAIL] Invalid amount: $filepath:$line_number"
                ((failures++))
            fi

        done < "$filepath"

    done

    if (( failures == start )); then
        echo "[PASS] CSV schema validation"
    fi
}

check_functional_test() {
    echo "===== Phase 5: Functional Test ====="

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "[PASS] Functional test"
    else
        echo "[FAIL] Functional test"
        ((failures++))
    fi
}

shopt -s nullglob

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo "================================"

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
