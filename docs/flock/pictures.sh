#!/usr/bin/env bash
# few.sh <xcresult> <out dir> <name>...: only the named FLOCK pictures, one small file each.
set -euo pipefail
R=$1; O=$2; shift 2; mkdir -p "$O"; T=/Users/sanger/agent-scratch/chirp-1/export-$(date +%s)
[ -f "$O/dir" ] && T=$(cat "$O/dir") || { ssh -o BatchMode=yes macmini "xcrun xcresulttool export attachments --path '$R' --output-path '$T' > /dev/null" 2>/dev/null; echo "$T" > "$O/dir"; }
ssh -o BatchMode=yes macmini "cat '$T/manifest.json'" > "$O/manifest.json" 2>/dev/null
python3 -I - "$O" "$@" > "$O/list" <<'P'
import json,sys,re
o,*want=sys.argv[1:]
for t in json.load(open(o+'/manifest.json')):
    for a in t['attachments']:
        n=re.sub(r'_\d+_[0-9A-F-]{36}','',a['suggestedHumanReadableName']).replace(' ','-').rsplit('.',1)[0]
        if n in want: print(n,a['exportedFileName'])
P
while read -r n f; do ssh -n -o BatchMode=yes macmini "sips -s format jpeg -s formatOptions 85 --resampleWidth 700 '$T/$f' --out '$T/$n.jpg' > /dev/null 2>&1; cat '$T/$n.jpg'" > "$O/$n.jpg" 2>/dev/null; done < "$O/list"
