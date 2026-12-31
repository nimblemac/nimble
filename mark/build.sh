#!/bin/sh
# Rebuilds Resources/mark.js, the moving logo, after editing this folder. Needs Node.
set -e
cd "$(dirname "$0")"
npm install --silent --no-save --no-package-lock three@0.180.0 esbuild@0.28.2
npx esbuild app-mark.js --bundle --minify --format=iife --outfile=../Resources/mark.js
