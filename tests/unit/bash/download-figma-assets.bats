#!/usr/bin/env bats
# Tests for download-figma-assets.sh

setup() {
    SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
    SCRIPT_PATH="$SCRIPT_DIR/../../../.apeekkit/scripts/bash/download-figma-assets.sh"

    # Create temp directory
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

# Helper
run_download() {
    run bash "$SCRIPT_PATH" "$@"
}

# =============================================================================
# Basic Functionality Tests
# =============================================================================

@test "download-figma-assets: shows help with --help" {
    run_download --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"--figma-url"* ]]
    [[ "$output" == *"--output-dir"* ]]
}

@test "download-figma-assets: exits with error when --figma-url not provided" {
    run_download --output-dir "$TEST_TEMP"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--figma-url is required"* ]]
}

@test "download-figma-assets: exits with error when --output-dir not provided" {
    run_download --figma-url "https://www.figma.com/file/ABC123/Design"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--output-dir is required"* ]]
}

# =============================================================================
# URL Parsing Tests
# =============================================================================

@test "download-figma-assets: extracts file key from /file/ URL" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123XYZ/My-Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ABC123XYZ"* ]]
}

@test "download-figma-assets: extracts file key from /design/ URL" {
    run_download \
        --figma-url "https://www.figma.com/design/DEF456ABC/Another-Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [[ "$output" == *"DEF456ABC"* ]]
}

@test "download-figma-assets: handles URL with query parameters" {
    run_download \
        --figma-url "https://www.figma.com/file/GHI789/Design?node-id=123-456&mode=design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [[ "$output" == *"GHI789"* ]]
}

@test "download-figma-assets: exits with error for invalid URL format" {
    run_download \
        --figma-url "https://example.com/not-figma" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Could not extract"* ]]
}

# =============================================================================
# Directory Creation Tests
# =============================================================================

@test "download-figma-assets: creates icons directory" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [ -d "$TEST_TEMP/assets/icons" ]
}

@test "download-figma-assets: creates images directory" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [ -d "$TEST_TEMP/assets/images" ]
}

@test "download-figma-assets: creates components directory" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [ -d "$TEST_TEMP/assets/components" ]
}

# =============================================================================
# Manifest Tests
# =============================================================================

@test "download-figma-assets: creates manifest.json" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [ -f "$TEST_TEMP/assets/manifest.json" ]
}

@test "download-figma-assets: manifest contains figma_file_key" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    key=$(jq -r '.figma_file_key' "$TEST_TEMP/assets/manifest.json")
    [ "$key" = "ABC123" ]
}

@test "download-figma-assets: manifest contains figma_url" {
    local url="https://www.figma.com/file/ABC123/Design"

    run_download \
        --figma-url "$url" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    stored_url=$(jq -r '.figma_url' "$TEST_TEMP/assets/manifest.json")
    [ "$stored_url" = "$url" ]
}

@test "download-figma-assets: manifest contains format" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets" \
        --format png
    [ "$status" -eq 0 ]

    format=$(jq -r '.format' "$TEST_TEMP/assets/manifest.json")
    [ "$format" = "png" ]
}

@test "download-figma-assets: manifest has null downloaded_at initially" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    downloaded=$(jq -r '.downloaded_at' "$TEST_TEMP/assets/manifest.json")
    [ "$downloaded" = "null" ]
}

@test "download-figma-assets: manifest has empty assets array" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    assets_count=$(jq '.assets | length' "$TEST_TEMP/assets/manifest.json")
    [ "$assets_count" -eq 0 ]
}

# =============================================================================
# Format Option Tests
# =============================================================================

@test "download-figma-assets: defaults to svg format" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    format=$(jq -r '.format' "$TEST_TEMP/assets/manifest.json")
    [ "$format" = "svg" ]
}

@test "download-figma-assets: accepts png format" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets" \
        --format png
    [ "$status" -eq 0 ]
    [[ "$output" == *"Format: png"* ]]
}

@test "download-figma-assets: rejects invalid format" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets" \
        --format jpg
    [ "$status" -eq 1 ]
    [[ "$output" == *"must be 'svg' or 'png'"* ]]
}

# =============================================================================
# Node ID Extraction Tests
# =============================================================================

@test "download-figma-assets: extracts node-id from URL" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design?node-id=123-456" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    node_id=$(jq -r '.node_id' "$TEST_TEMP/assets/manifest.json")
    [ "$node_id" = "123-456" ]
}

@test "download-figma-assets: handles URL without node-id" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    node_id=$(jq -r '.node_id' "$TEST_TEMP/assets/manifest.json")
    [ "$node_id" = "null" ]
}

# =============================================================================
# Output Tests
# =============================================================================

@test "download-figma-assets: shows next steps" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [[ "$output" == *"NEXT STEPS"* ]]
    [[ "$output" == *"/apeekkit.ui"* ]]
}

@test "download-figma-assets: shows created directories" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
    [[ "$output" == *"icons/"* ]]
    [[ "$output" == *"images/"* ]]
}

# =============================================================================
# Idempotency Tests
# =============================================================================

@test "download-figma-assets: can run twice without error" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    # Run again
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]
}

@test "download-figma-assets: overwrites manifest on second run" {
    run_download \
        --figma-url "https://www.figma.com/file/ABC123/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    # Change URL and run again
    run_download \
        --figma-url "https://www.figma.com/file/NEW789/Design" \
        --output-dir "$TEST_TEMP/assets"
    [ "$status" -eq 0 ]

    key=$(jq -r '.figma_file_key' "$TEST_TEMP/assets/manifest.json")
    [ "$key" = "NEW789" ]
}
