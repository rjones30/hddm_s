#!/bin/bash
# deps_cache_key.sh PREFIX DEP...
# Prints an actions/cache key for a layer of the dependency build: PREFIX
# (layer, platform, cibuildwheel version and build image), a hash of the
# dependency build recipe in setup.py (build_and_install and the sources
# table), and the current upstream commit of each DEP, so that a cached layer
# is reused only while none of these has changed.
set -u
prefix=$1; shift
tmp=$(mktemp)
echo "$prefix" > "$tmp"
recipe=$(awk '/^ *def build_and_install/ {p=1} /^ *def finish_hddm_module/ {p=0} p' setup.py)
[ -n "$recipe" ] || recipe=$(cat setup.py)   # fall back to the whole file
echo "$recipe" | git hash-object --stdin >> "$tmp"
for name in "$@"; do
  url=$(sed -nE "s/^ *\"$name\\.url\": *\"([^\"]*)\".*/\\1/p" setup.py)
  tag=$(sed -nE "s/^ *\"$name\\.tag\": *\"([^\"]*)\".*/\\1/p" setup.py)
  [ -n "$url" ] || { echo "no $name.url in setup.py" >&2; exit 1; }
  ref=${tag:-HEAD}
  out=FAILED
  for attempt in 1 2 3 4 5; do
    if out=$(git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 \
             ls-remote "$url" "$ref"); then
      break
    fi
    out=FAILED
    sleep $((10 * attempt))
  done
  if [ "$out" = FAILED ]; then
    echo "git ls-remote $url $ref failed" >&2
    exit 1
  fi
  echo "$name $url $ref $out" >> "$tmp"
done
echo "deps-$prefix-$(git hash-object "$tmp" | cut -c1-16)"
rm -f "$tmp"
