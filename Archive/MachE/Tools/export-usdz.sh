#!/bin/sh
# Rebuilds MachEViewer/MachE.usdz from the shapes in Tools. Needs only Xcode.
set -e
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -O -wmo -swift-version 6 -parse-as-library -o "$work/export" \
    Tools/*.swift MachEViewer/Model/SurfaceMesh.swift MachEViewer/Model/Curve.swift
"$work/export" "$work/MachE.usda" "$@"
usdcat "$work/MachE.usda" -o "$work/MachE.usdc"
(cd "$work" && usdzip MachE.usdz MachE.usdc)
usdchecker --arkit "$work/MachE.usdz"
mv "$work/MachE.usdz" MachEViewer/MachE.usdz
ls -lh MachEViewer/MachE.usdz
