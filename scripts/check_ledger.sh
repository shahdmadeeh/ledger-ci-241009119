#!/usr/bin/env bash

failures=0

check_structure() {
    echo "Phase 1: Checking project structure..."

    local dirs=("batches" "scripts" "tests/sample_batches")

    for dir in "${dirs[@]}"; do
        if [[ -d "$dir" ]]; then
            echo "PASS: $dir exists"
        else
            echo "FAIL: $dir missing"
            ((failures++))
        fi
    done

    if [[ -f "tests/expected_output.txt" ]]; then
        echo "PASS: expected_output.txt exists"
    else
        echo "FAIL: expected_output.txt missing"
        ((failures++))
    fi
}

check_scripts() {
    echo "Phase 2: Checking scripts..."

    local script

    for script in scripts/*.sh; do
        [[ -f "$script" ]] || continue

        if [[ "$(head -n 1 "$script")" != "#!/usr/bin/env bash" && "$(head -n 1 "$script")" != "#!/bin/bash" ]]; then
            echo "FAIL: Invalid shebang in $script"
            ((failures++))
        fi

        if [[ ! -x "$script" ]]; then
            echo "FAIL: $script is not executable"
            ((failures++))
        fi

        if ! bash -n "$script"; then
            echo "FAIL: Syntax error in $script"
            ((failures++))
        fi
    done
}

check_secrets() {
    echo "Phase 3: Scanning for secrets..."

    if grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/; then
        echo "FAIL: Possible secret detected"
        ((failures++))
    else
        echo "PASS: No secrets found"
    fi
}

check_batches() {
    echo "Phase 4: Validating CSV files..."

    local file
    local tx_id category status amount extra

    for file in batches/*.csv; do
        if [[ ! -s "$file" ]]; then
            echo "FAIL: Empty CSV file: $file"
            ((failures++))
            continue
        fi

        while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id$category$status$amount$extra" ]]; do

            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "FAIL: Invalid columns in $file"
                ((failures++))
                continue
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "FAIL: Invalid status in $file"
                ((failures++))
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                echo "FAIL: Invalid amount in $file"
                ((failures++))
            fi

        done < "$file"
    done
}

check_functional_test() {
    echo "Phase 5: Running functional test..."

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "PASS: Functional test"
    else
        echo "FAIL: Functional test"
        ((failures++))
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
