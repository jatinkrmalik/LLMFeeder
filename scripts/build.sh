#!/bin/bash

set -euo pipefail

# LLMFeeder Build Script
# Consolidated build script for generating Chrome, Firefox, Safari, and source packages
# Usage: ./scripts/build.sh [chrome|firefox|safari|source|all]

# Default values
VERSION="2.2.1"
TARGET="all"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
DIST_DIR="$ROOT_DIR/dist"
TEMP_DIR="$ROOT_DIR/.tmp-build"
EXT_DIR="$ROOT_DIR/extension"

# Process command line arguments
if [ $# -gt 0 ]; then
  case "$1" in
    "chrome"|"firefox"|"safari"|"source")
      TARGET="$1"
      ;;
    "all")
      TARGET="all"
      ;;
    "--help"|"-h")
      echo "Usage: $0 [chrome|firefox|safari|source|all]"
      echo "  chrome  - Build Chrome package only"
      echo "  firefox - Build Firefox package only"
      echo "  safari  - Build Safari package only (experimental)"
      echo "  source  - Build source package only"
      echo "  all     - Build all packages (default)"
      echo ""
      echo "  --version VERSION - Set version number (default: 1.0.1)"
      echo "  --help|-h         - Show this help message"
      exit 0
      ;;
    "--version")
      if [ $# -gt 1 ]; then
        VERSION="$2"
        shift
      else
        echo "Error: --version requires a version number"
        exit 1
      fi
      ;;
    *)
      echo "Unknown option: $1"
      echo "Use --help for usage information"
      exit 1
      ;;
  esac
  shift
fi

if ! command -v zip >/dev/null 2>&1; then
  echo "Error: zip is required"
  exit 1
fi

if [ "$TARGET" != "source" ] && ! command -v jq >/dev/null 2>&1; then
  echo "Error: jq is required for browser packages"
  exit 1
fi

# Create distribution directory if it doesn't exist
mkdir -p "$DIST_DIR"

# Clean up any existing temp directories
rm -rf "$TEMP_DIR" 2>/dev/null
mkdir -p "$TEMP_DIR"

# Print build information
echo "LLMFeeder Build Script"
echo "======================"
echo "Version: $VERSION"
echo "Target: $TARGET"
echo "Output directory: $DIST_DIR"
echo ""

# Function to build Chrome package
build_chrome() {
  echo "Building Chrome package..."
  
  # Remove any existing Chrome output files
  rm -f "$DIST_DIR/LLMFeeder-Chrome-v$VERSION.zip" 2>/dev/null
  
  # Create a clean temporary directory
  CHROME_DIR="$TEMP_DIR/chrome"
  rm -rf "$CHROME_DIR" 2>/dev/null
  mkdir -p "$CHROME_DIR"
  
  # Copy extension files to temp directory
  echo "Copying files for Chrome package..."
  cp "$EXT_DIR/background.js" "$CHROME_DIR/"
  cp "$EXT_DIR/content.js" "$CHROME_DIR/"
  cp "$EXT_DIR/popup.html" "$CHROME_DIR/"
  cp "$EXT_DIR/popup.js" "$CHROME_DIR/"
  cp "$EXT_DIR/multi-tab-utils.js" "$CHROME_DIR/"
  cp "$EXT_DIR/shortcut-utils.js" "$CHROME_DIR/"
  cp "$EXT_DIR/settings.js" "$CHROME_DIR/"
  cp "$EXT_DIR/styles.css" "$CHROME_DIR/"
  cp "$EXT_DIR/token-counter.js" "$CHROME_DIR/" 2>/dev/null || echo "Warning: token-counter.js not found"
  
  # Create directories and copy additional files
  mkdir -p "$CHROME_DIR/icons"
  mkdir -p "$CHROME_DIR/libs"
  cp "$EXT_DIR/icons/"* "$CHROME_DIR/icons/" 2>/dev/null
  cp "$EXT_DIR/libs/"* "$CHROME_DIR/libs/" 2>/dev/null
  
  # Create Chrome-specific manifest
  echo "Using jq to create Chrome manifest..."
  # Remove Firefox-specific settings and "menus" permission (Chrome doesn't support it)
  jq 'del(.browser_specific_settings) | .permissions = (.permissions - ["menus"])' "$EXT_DIR/manifest.json" > "$CHROME_DIR/manifest.json"
  
  # Create the ZIP file
  echo "Creating Chrome ZIP file..."
  (cd "$CHROME_DIR" && zip -r "$DIST_DIR/LLMFeeder-Chrome-v$VERSION.zip" * -q)
  
  echo "Chrome package created: $DIST_DIR/LLMFeeder-Chrome-v$VERSION.zip"
  return 0
}

# Function to build Firefox package
build_firefox() {
  echo "Building Firefox package..."
  
  # Remove any existing Firefox output files
  rm -f "$DIST_DIR/LLMFeeder-Firefox-v$VERSION.zip" 2>/dev/null
  
  # Create a clean temporary directory
  FIREFOX_DIR="$TEMP_DIR/firefox"
  rm -rf "$FIREFOX_DIR" 2>/dev/null
  mkdir -p "$FIREFOX_DIR"
  
  # Copy extension files to temp directory
  echo "Copying files for Firefox package..."
  cp "$EXT_DIR/background.js" "$FIREFOX_DIR/"
  cp "$EXT_DIR/content.js" "$FIREFOX_DIR/"
  cp "$EXT_DIR/popup.html" "$FIREFOX_DIR/"
  cp "$EXT_DIR/popup.js" "$FIREFOX_DIR/"
  cp "$EXT_DIR/multi-tab-utils.js" "$FIREFOX_DIR/"
  cp "$EXT_DIR/shortcut-utils.js" "$FIREFOX_DIR/"
  cp "$EXT_DIR/settings.js" "$FIREFOX_DIR/"
  cp "$EXT_DIR/styles.css" "$FIREFOX_DIR/"
  cp "$EXT_DIR/token-counter.js" "$FIREFOX_DIR/" 2>/dev/null || echo "Warning: token-counter.js not found"
  
  # Create directories and copy additional files
  mkdir -p "$FIREFOX_DIR/icons"
  mkdir -p "$FIREFOX_DIR/libs"
  cp "$EXT_DIR/icons/"* "$FIREFOX_DIR/icons/" 2>/dev/null
  cp "$EXT_DIR/libs/"* "$FIREFOX_DIR/libs/" 2>/dev/null
  
  # Create Firefox-specific manifest with required settings
  echo "Using jq to create Firefox manifest..."
  # For Firefox 109, modify the background section to use scripts instead of service_worker
  jq '
    .browser_specific_settings = {
      "gecko": {
        "id": "llmfeeder@j47.in",
        "strict_min_version": "109.0"
      }
    } |
    if has("background") then
      .background = {
        "scripts": ["libs/jszip.min.js", "shortcut-utils.js", "settings.js", "multi-tab-utils.js", "background.js"]
      }
    else
      .
    end
    ' "$EXT_DIR/manifest.json" > "$FIREFOX_DIR/manifest.json"
  
  # Create the ZIP file
  echo "Creating Firefox ZIP file..."
  (cd "$FIREFOX_DIR" && zip -r "$DIST_DIR/LLMFeeder-Firefox-v$VERSION.zip" * -q)
  
  echo "Firefox package created: $DIST_DIR/LLMFeeder-Firefox-v$VERSION.zip"
  return 0
}

# Function to build Safari package (experimental, for "Add Temporary Extension...")
build_safari() {
  echo "Building Safari package..."
  
  # Remove any existing Safari output files
  rm -f "$DIST_DIR/LLMFeeder-Safari-v$VERSION.zip" 2>/dev/null
  
  # Create a clean temporary directory
  SAFARI_DIR="$TEMP_DIR/safari"
  rm -rf "$SAFARI_DIR" 2>/dev/null
  mkdir -p "$SAFARI_DIR"
  
  # Copy extension files to temp directory
  echo "Copying files for Safari package..."
  cp -R "$EXT_DIR/." "$SAFARI_DIR/"
  
  # Create Safari-specific manifest
  echo "Using jq to create Safari manifest..."
  # Safari 18 added the "tab" context and icons for context menus.
  # "menus" is only an alias of "contextMenus" there.
  jq '
    .browser_specific_settings = { "safari": { "strict_min_version": "18.0" } } |
    .permissions = (.permissions - ["menus"])
    ' "$EXT_DIR/manifest.json" > "$SAFARI_DIR/manifest.json"
  
  # Create the ZIP file
  echo "Creating Safari ZIP file..."
  (cd "$SAFARI_DIR" && zip -r "$DIST_DIR/LLMFeeder-Safari-v$VERSION.zip" * -q)
  
  echo "Safari package created: $DIST_DIR/LLMFeeder-Safari-v$VERSION.zip"
  return 0
}

# Function to build source package
build_source() {
  echo "Building source package..."
  
  # Remove any existing source output files
  rm -f "$DIST_DIR/LLMFeeder-Source-v$VERSION.zip" 2>/dev/null
  
  # Create a clean temporary directory
  SOURCE_DIR="$TEMP_DIR/source"
  rm -rf "$SOURCE_DIR" 2>/dev/null
  mkdir -p "$SOURCE_DIR"
  
  # Copy extension files to temp directory
  echo "Copying files for source package..."
  cp "$EXT_DIR/background.js" "$SOURCE_DIR/"
  cp "$EXT_DIR/content.js" "$SOURCE_DIR/"
  cp "$EXT_DIR/popup.html" "$SOURCE_DIR/"
  cp "$EXT_DIR/popup.js" "$SOURCE_DIR/"
  cp "$EXT_DIR/multi-tab-utils.js" "$SOURCE_DIR/"
  cp "$EXT_DIR/shortcut-utils.js" "$SOURCE_DIR/"
  cp "$EXT_DIR/settings.js" "$SOURCE_DIR/"
  cp "$EXT_DIR/styles.css" "$SOURCE_DIR/"
  cp "$EXT_DIR/token-counter.js" "$SOURCE_DIR/" 2>/dev/null || echo "Warning: token-counter.js not found"
  cp "$EXT_DIR/manifest.json" "$SOURCE_DIR/"
  
  # Create directories and copy additional files
  mkdir -p "$SOURCE_DIR/icons"
  mkdir -p "$SOURCE_DIR/libs"
  cp "$EXT_DIR/icons/"* "$SOURCE_DIR/icons/" 2>/dev/null
  cp "$EXT_DIR/libs/"* "$SOURCE_DIR/libs/" 2>/dev/null
  
  # Create the ZIP file
  echo "Creating source ZIP file..."
  (cd "$SOURCE_DIR" && zip -r "$DIST_DIR/LLMFeeder-Source-v$VERSION.zip" * -q)
  
  echo "Source package created: $DIST_DIR/LLMFeeder-Source-v$VERSION.zip"
  return 0
}

# Build the specified package(s)
case "$TARGET" in
  "chrome")
    build_chrome
    ;;
  "firefox")
    build_firefox
    ;;
  "safari")
    build_safari
    ;;
  "source")
    build_source
    ;;
  "all")
    build_chrome
    echo ""
    build_firefox
    echo ""
    build_safari
    echo ""
    build_source
    ;;
esac

# Clean up
if [ -d "$TEMP_DIR" ]; then
  echo ""
  echo "Cleaning up temporary files..."
  rm -rf "$TEMP_DIR"
fi

echo ""
echo "Build completed successfully!"
echo "Output files can be found in: $DIST_DIR"
