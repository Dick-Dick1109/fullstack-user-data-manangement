#!/bin/bash

# Build Assets Script
# This script ensures that Vite assets are properly built for the Laravel application

set -e

echo "Building Vite assets for Laravel application..."

# Check if node_modules exists
if [ ! -d "node_modules" ]; then
    echo "Installing npm dependencies..."
    npm ci --include=dev
fi

# Build the assets
echo "Building assets with Vite..."
npm run build

# Verify the build was successful
if [ -f "public/build/manifest.json" ] && [ -s "public/build/manifest.json" ]; then
    echo "✅ Assets built successfully!"
    echo "Manifest contents:"
    cat public/build/manifest.json | jq . 2>/dev/null || cat public/build/manifest.json
else
    echo "❌ Asset build failed - manifest.json is missing or empty"
    exit 1
fi

echo "Asset build completed successfully!"
