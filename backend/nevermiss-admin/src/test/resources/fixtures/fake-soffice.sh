#!/bin/sh
# 测试替身：模拟 LibreOffice 的 --convert-to 行为。
# 用法与真实 soffice 一致：--convert-to <fmt> --outdir <dir> <input>
# 目的：在无 LibreOffice 的环境下验证 ProcessBuilder 参数拼装、超时与清理逻辑。
FMT=""
OUTDIR=""
INPUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --convert-to) FMT="$2"; shift 2 ;;
    --outdir) OUTDIR="$2"; shift 2 ;;
    -env:UserInstallation=*) shift ;;
    --headless|--norestore) shift ;;
    *) INPUT="$1"; shift ;;
  esac
done

if [ -z "$FMT" ] || [ -z "$OUTDIR" ] || [ -z "$INPUT" ]; then
  echo "missing args" >&2
  exit 2
fi

BASE=$(basename "$INPUT")
NAME="${BASE%.*}"
OUT="$OUTDIR/$NAME.$FMT"

if [ "$FMT" = "pdf" ]; then
  printf '%%PDF-1.4\nfake pdf body\n' > "$OUT"
else
  printf 'fake %s body\n' "$FMT" > "$OUT"
fi
echo "convert $INPUT -> $OUT"
exit 0
