#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p target
qa=$(mktemp -d "$PWD/target/ui.XXXXXXXX")
trap 'rm -rf "$qa"' EXIT
if [ "$1" = build ]; then
    mkdir -p "$qa/tests" "$qa/target/include"
    cp -R target/include/Sparkle "$qa/target/include/"
    cp -R src native "$qa/"
    cp tests/panel_driver.m "$qa/tests/"
    sed 's|"native/panel.m"|"tests/panel_driver.m"|' package.blood > "$qa/package.blood"
    (cd "$qa" && "${BLOOD:-blood}" build vena.main -o VenaQA)
    mv "$qa/VenaQA" target/VenaQA
    exit
fi
if [ -n "${VENA_CAPTURES:-}" ]; then
    mkdir -p "$VENA_CAPTURES"
    export VENA_CAPTURES="$(cd "$VENA_CAPTURES" && pwd)"
fi
export VENA_HOME="$qa"
/usr/bin/perl -e 'alarm 15; exec @ARGV or die $!' ./target/VenaQA
