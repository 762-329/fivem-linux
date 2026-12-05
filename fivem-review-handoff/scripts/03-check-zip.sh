#!/usr/bin/env bash
# Phase 3: inspect the built zip WITHOUT running anything from it.
# Usage: 03-check-zip.sh <fivem-client.zip (build-1)> <new-empty-workdir>
# Downloads the previously reviewed izmystic build-12 zip for comparison.
# Needs: unzip, strings (binutils), sha256sum, python3. The strings scan takes several minutes.
set -euo pipefail
ZIP=$(realpath "${1:?usage: $0 <zip> <new-empty-workdir>}"); W=${2:?workdir}
REF_URL=https://github.com/izmystic/fivem-linux/releases/download/build-12/fivem-client.zip
REF_SHA=f2d9a298225b89e01824bc57d9609d62354e9debd044bf288702b7ff7831e189
mkdir -p "$W"; [ -z "$(ls -A "$W")" ] || { echo "refusing: $W not empty"; exit 1; }
cd "$W"; mkdir ref x1 x12 nested
fail=0; check(){ if [ "$2" = "$3" ]; then echo "PASS $1: $2"; else echo "FAIL $1: got $2, expected $3"; fail=1; fi; }

curl -sSfL -o ref/fivem-client.zip "$REF_URL"
check "build-12 reference sha256" "$(sha256sum ref/fivem-client.zip | cut -d' ' -f1)" "$REF_SHA"

unzip -tq "$ZIP" >/dev/null && echo "PASS zip integrity"
unzip -Z1 "$ZIP" | grep -v '/$' | sort > build1.files
unzip -Z1 ref/fivem-client.zip | grep -v '/$' | sort > ref12.files
check "file count" "$(wc -l < build1.files)" 419
check "file list identical to build-12" "$(comm -3 build1.files ref12.files | wc -l)" 0
for f in FiveM/FiveM.exe FiveM/FiveM.com FiveM/FiveM_Diag.exe FiveM/FiveM.exe.formaldev; do grep -qx "$f" build1.files && echo "PASS present: $f" || { echo "FAIL missing: $f"; fail=1; }; done
check "SubProcess .bin count" "$(grep -c 'CitizenFX_SubProcess_.*\.bin$' build1.files)" 20
check "formaldev is empty" "$(unzip -p "$ZIP" FiveM/FiveM.exe.formaldev | wc -c)" 0

unzip -q "$ZIP" -d x1; unzip -q ref/fivem-client.zip -d x12
diff -rq x1 x12 | sed -E 's#^Files x1/(.*) and x12/.* differ#\1#' > differ.txt || true
echo; echo "Files differing from build-12: $(wc -l < differ.txt)"; sed -E 's/.*\.//' differ.txt | sort | uniq -c | sort -rn
echo "Differing files that are NOT compiled binaries (must be explained):"
grep -vE '\.(dll|exe|com|bin|pdb)$' differ.txt | while read -r f; do
  case "$f" in
    *.zip) a=$(unzip -p "x1/$f" | sha256sum); b=$(unzip -p "x12/$f" | sha256sum)
           [ "$a" = "$b" ] && echo "  $f: inner content identical (zip metadata only)" || { echo "  FAIL $f: inner content differs"; fail=1; } ;;
    *.json) python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))==json.load(open(sys.argv[2])) else 1)' "x1/$f" "x12/$f" \
           && echo "  $f: semantically identical JSON" || { echo "  FAIL $f: JSON differs"; fail=1; } ;;
    *) echo "  REVIEW $f"; fail=1 ;;
  esac
done

echo; echo "Extracting nested zips and collecting strings (slow)..."
find x1 -name '*.zip' | while read -r z; do d="nested/$(basename "$z" .zip)"; mkdir -p "$d"; unzip -q -o "$z" -d "$d"; done
find x1 nested -type f \( -iname '*.dll' -o -iname '*.exe' -o -iname '*.com' -o -iname '*.bin' -o -iname '*.js' -o -iname '*.mjs' -o -iname '*.html' -o -iname '*.json' -o -iname '*.lua' -o -iname '*.rpf' \) -print0 \
  | xargs -0 -P"$(nproc)" -I{} sh -c '{ strings -a -n 8 "$1"; strings -a -n 8 -el "$1"; } | sed "s#^#$1\t#"' _ {} > strings.all
hostre='\b(https?|wss?|ftp)://([^/@ "'"'"']*@)?[a-zA-Z0-9._-]+'
cut -f2- strings.all | grep -oE "$hostre" | sed -E 's#^[a-zA-Z]+://([^@]*@)?##' | tr A-Z a-z | sort | uniq -c | sort -rn > hosts.txt
awk -F'\t' '{print $1"\t"$2}' strings.all | grep -E "$hostre" | perl -ne 'chomp; ($f,$s)=split /\t/,$_,2; while($s=~m{(?:https?|wss?|ftp)://(?:[^/@ "\x27]*@)?([A-Za-z0-9._-]+)}g){print "$f\t".lc($1)."\n"}' | sort -u > filehost.tsv
cut -f2- strings.all | grep -oE '(^|[^0-9.])((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])([^0-9.]|$)' | grep -oE '([0-9]+\.){3}[0-9]+' | sort | uniq -c | sort -rn > ips.txt
echo "unique URL hosts: $(wc -l < hosts.txt)   unique IPv4-looking strings: $(wc -l < ips.txt)"
echo "Hosts NOT from libcef.dll (Chromium) or node.dll -> review: $W/filehost.tsv"
grep -vE 'libcef\.dll|/node\.dll' filehost.tsv | cut -f2 | sort -u | tr '\n' ' '; echo

echo; echo "Hosts in rebuilt binaries vs build-12's copies of the same files:"
ext(){ grep -oiE "$hostre" | sed -E 's#^[a-zA-Z]+://([^@]*@)?##' | tr A-Z a-z | sort -u; }
grep -E '\.(dll|exe|com|bin)$' differ.txt | while read -r f; do strings -a -n 8 "x1/$f"; strings -a -n 8 -el "x1/$f"; done | ext > new_hosts.txt
grep -E '\.(dll|exe|com|bin)$' differ.txt | while read -r f; do strings -a -n 8 "x12/$f"; strings -a -n 8 -el "x12/$f"; done | ext > ref_hosts.txt
check "hosts added vs build-12" "$(comm -23 new_hosts.txt ref_hosts.txt | wc -l)" 0
check "hosts removed vs build-12" "$(comm -13 new_hosts.txt ref_hosts.txt | wc -l)" 0

echo; echo "IPv4 strings other than version-like x.0.0.0 / X.509 OIDs (each must be explained):"
awk '{print $2}' ips.txt | awk -F. '!($2==0 && $3==0) && !($1==2 && $2==5) && !($1==1 && $2==3)' | while read -r ip; do
  printf '  %-16s %s\n' "$ip" "$(grep -F "$ip" strings.all | cut -f1 | sed 's#.*/##' | sort -u | head -5 | tr '\n' ' ')"; done
echo; echo "Outputs in $W (strings.all, hosts.txt, filehost.tsv, ips.txt, differ.txt)."
[ $fail = 0 ] && echo "AUTOMATED CHECKS PASSED (manual review of hosts/IPs still required)" || { echo "SOME CHECKS FAILED OR NEED REVIEW"; exit 1; }
