#!/bin/bash
# deps_cache_key.sh PREFIX
# Prints the actions/cache key for the dependency build tree (HDDM_BUILD_ROOT):
# PREFIX (Python, platform, cibuildwheel and runner image), a hash of setup.py,
# and the current upstream commit of every dependency listed in setup.py, so the
# cached build is reused only while none of these has changed.
set -u
prefix=$1
tmp=$(mktemp)
echo "$prefix" > "$tmp"
git hash-object setup.py >> "$tmp"
grep -E '^ *"[^"]+\.(url|tag)": *"[^"]*"' setup.py |
  sed -E 's/^ *"([^"]+)\.(url|tag)": *"([^"]*)".*/\1 \2 \3/' > "$tmp.src"
while read -r name field value; do
  [ "$field" = url ] || continue
  tag=$(awk -v n="$name" '$1 == n && $2 == "tag" {print $3}' "$tmp.src")
  ref=${tag:-HEAD}
  out=
  for attempt in 1 2 3 4 5; do
    if out=$(git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 \
             ls-remote "$value" "$ref"); then
      break
    fi
    out=FAILED
    sleep $((10 * attempt))
  done
  if [ "$out" = FAILED ]; then
    echo "git ls-remote $value $ref failed" >&2
    exit 1
  fi
  echo "$name $ref $out" >> "$tmp"
done < "$tmp.src"
echo "deps-$prefix-$(git hash-object "$tmp" | cut -c1-16)"
rm -f "$tmp" "$tmp.src"
