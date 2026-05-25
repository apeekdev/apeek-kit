#!/usr/bin/env bats
# Tests for design-system.json manifest loading and validation

setup() {
    SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
    FIXTURES_DIR="$SCRIPT_DIR/../fixtures/design-system"
    
    # Create temp directory for tests
    TEST_TEMP="$(mktemp -d)"
    
    # Create fixtures directory if not exists
    mkdir -p "$FIXTURES_DIR"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

# =============================================================================
# Manifest Structure Tests
# =============================================================================

@test "design-system: valid manifest has required fields" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "name": "@test/ui",
  "version": "1.0.0",
  "tokens_source": "src/tokens/globals.css",
  "tokens": {
    "--primary": "#155DFC"
  },
  "components": {
    "Button": {
      "import": "@test/ui"
    }
  },
  "rules": []
}
EOF

    # Validate JSON structure
    run jq -e '.name and .tokens and .components' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
}

@test "design-system: manifest has tokens object" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "name": "@test/ui",
  "tokens": {
    "--primary": "#155DFC",
    "--destructive": "#DC2626"
  },
  "components": {},
  "rules": []
}
EOF

    run jq -e '.tokens | keys | length > 0' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
}

@test "design-system: manifest has components object" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "name": "@test/ui",
  "tokens": {},
  "components": {
    "Button": {
      "import": "@test/ui",
      "variants": ["default", "destructive"]
    }
  },
  "rules": []
}
EOF

    run jq -e '.components.Button.import' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
    [ "$output" = '"@test/ui"' ]
}

@test "design-system: manifest has rules array" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "name": "@test/ui",
  "tokens": {},
  "components": {},
  "rules": [
    "Use token classes instead of hex values",
    "Import DS components from @test/ui"
  ]
}
EOF

    run jq -e '.rules | length' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
    [ "$output" = '2' ]
}

# =============================================================================
# Token Lookup Tests
# =============================================================================

@test "design-system: can lookup token by hex value" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "name": "@test/ui",
  "tokens": {
    "--primary": "#155DFC",
    "--destructive": "#DC2626",
    "--background": "#FFFFFF"
  },
  "components": {},
  "rules": []
}
EOF

    # Lookup --primary by hex
    run jq -r '.tokens | to_entries | .[] | select(.value == "#155DFC") | .key' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
    [ "$output" = '--primary' ]
}

@test "design-system: hex lookup is case-insensitive" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "tokens": {
    "--primary": "#155DFC"
  }
}
EOF

    # Lookup with lowercase hex
    hex_upper="#155DFC"
    hex_lower="#155dfc"
    
    token_upper=$(jq -r --arg hex "$hex_upper" '.tokens | to_entries | .[] | select(.value == $hex) | .key' "$TEST_TEMP/design-system.json")
    
    # For case-insensitive, we need to normalize
    token_lower=$(jq -r --arg hex "$hex_lower" '.tokens | to_entries | .[] | select((.value | ascii_downcase) == ($hex | ascii_downcase)) | .key' "$TEST_TEMP/design-system.json")
    
    [ "$token_upper" = '--primary' ]
    [ "$token_lower" = '--primary' ]
}

# =============================================================================
# Component Lookup Tests
# =============================================================================

@test "design-system: can get component import path" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "name": "@example/ui",
  "components": {
    "Button": {
      "import": "@example/ui",
      "variants": ["default", "destructive", "outline"]
    },
    "Input": {
      "import": "@example/ui"
    }
  }
}
EOF

    run jq -r '.components.Button.import' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
    [ "$output" = '@example/ui' ]
}

@test "design-system: can list all component names" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "components": {
    "Button": { "import": "@lib/ui" },
    "Input": { "import": "@lib/ui" },
    "Card": { "import": "@lib/ui" }
  }
}
EOF

    run jq -r '.components | keys | .[]' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Button"* ]]
    [[ "$output" == *"Input"* ]]
    [[ "$output" == *"Card"* ]]
}

@test "design-system: can get component variants" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "components": {
    "Button": {
      "import": "@lib/ui",
      "variants": ["default", "destructive", "outline", "ghost"],
      "sizes": ["sm", "default", "lg"]
    }
  }
}
EOF

    run jq -r '.components.Button.variants | length' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
    [ "$output" = '4' ]
}

# =============================================================================
# Validation Tests
# =============================================================================

@test "design-system: detect hardcoded color that has token" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "tokens": {
    "--primary": "#155DFC"
  }
}
EOF

    # Simulated code with hardcoded color
    code='className="bg-[#155DFC] text-white"'
    
    # Extract hex values from code
    hex=$(echo "$code" | grep -oE '#[0-9A-Fa-f]{6}' | head -1)
    
    # Check if token exists for this hex
    token=$(jq -r --arg hex "$hex" '.tokens | to_entries | .[] | select(.value == $hex) | .key' "$TEST_TEMP/design-system.json")
    
    [ -n "$token" ]
    [ "$token" = '--primary' ]
}

@test "design-system: no violation for non-token hex" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "tokens": {
    "--primary": "#155DFC"
  }
}
EOF

    # Code with custom color not in tokens
    hex="#ABC123"
    
    # Check if token exists
    token=$(jq -r --arg hex "$hex" '.tokens | to_entries | .[] | select(.value == $hex) | .key' "$TEST_TEMP/design-system.json")
    
    # Should be empty (no token for this hex)
    [ -z "$token" ]
}

# =============================================================================
# Full Manifest Test (example design system)
# =============================================================================

@test "design-system: full manifest is valid" {
    cat > "$TEST_TEMP/design-system.json" << 'EOF'
{
  "name": "@example/ui",
  "version": "0.1.0",
  "tokens_source": "src/tokens/globals.css",
  "tokens": {
    "--primary": "#155DFC",
    "--primary-foreground": "#FFFFFF",
    "--destructive": "#DC2626",
    "--destructive-foreground": "#FFFFFF",
    "--background": "#FFFFFF",
    "--foreground": "#364153",
    "--muted-foreground": "#737373",
    "--border": "#E5E5E5",
    "--accent": "#F59E0B",
    "--page-background": "#F4F5F7"
  },
  "components": {
    "Button": {
      "import": "@example/ui",
      "variants": ["default", "destructive", "outline", "secondary", "ghost", "link"],
      "sizes": ["default", "sm", "lg", "icon"]
    },
    "Input": { "import": "@example/ui" },
    "Card": { "import": "@example/ui" },
    "DropdownMenu": { "import": "@example/ui" },
    "AlertDialog": { "import": "@example/ui" },
    "Checkbox": { "import": "@example/ui" },
    "Label": { "import": "@example/ui" },
    "Toast": { "import": "@example/ui" }
  },
  "rules": [
    "Use token classes (bg-primary) instead of hex values (bg-[#155DFC])",
    "Import DS components from @example/ui, not local re-implementations",
    "Use className for style overrides, never inline styles",
    "Prefer existing DS component + override over creating new component",
    "EXTRACT from Figma, do NOT interpret or add elements",
    "If Figma shows blue delete button (#155dfc), use blue NOT red"
  ]
}
EOF

    # Validate structure
    run jq -e '.name and .tokens and .components and .rules' "$TEST_TEMP/design-system.json"
    [ "$status" -eq 0 ]
    
    # Check token count
    token_count=$(jq '.tokens | keys | length' "$TEST_TEMP/design-system.json")
    [ "$token_count" -eq 10 ]
    
    # Check component count
    comp_count=$(jq '.components | keys | length' "$TEST_TEMP/design-system.json")
    [ "$comp_count" -eq 8 ]
    
    # Check rules count
    rules_count=$(jq '.rules | length' "$TEST_TEMP/design-system.json")
    [ "$rules_count" -eq 6 ]
}
