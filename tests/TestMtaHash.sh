#!/usr/bin/env bash
#
# Tests for PacketCable MTA config-hash generation (-na, -eu, -H).
#
set -u

DOCSIS=../src/docsis
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

CFG="$TMP/mta.cfg"
cat > "$CFG" <<'EOF'
Main
{
	MtaConfigDelimiter 1;
	MtaConfigDelimiter 255;
}
EOF

fail() {
  echo "MTA hash test failed: $*"
  exit 1
}

check_oid() {
  local cm="$1" oid="$2" what="$3"
  "$DOCSIS" -o -d "$cm" 2>/dev/null \
    | grep -q "SnmpMibObject $oid HexString" \
    || fail "$what did not produce OID $oid"
}

# CableLabs (-na)
"$DOCSIS" -na -p "$CFG" "$TMP/na.cm" >/dev/null 2>&1 || fail "-na encode"
check_oid "$TMP/na.cm" ".1.3.6.1.4.1.4491.2.2.1.1.2.7.0" "-na"

# Excentis (-eu)
"$DOCSIS" -eu -p "$CFG" "$TMP/eu.cm" >/dev/null 2>&1 || fail "-eu encode"
check_oid "$TMP/eu.cm" ".1.3.6.1.4.1.7432.1.1.2.9.0" "-eu"

# IETF (-ietf)
"$DOCSIS" -ietf -p "$CFG" "$TMP/ietf.cm" >/dev/null 2>&1 || fail "-ietf encode"
check_oid "$TMP/ietf.cm" ".1.3.6.1.2.1.140.1.2.11.0" "-ietf"

# Custom numeric OID (-H)
"$DOCSIS" -H .1.3.6.1.2.1.140.1.2.11.0 -p "$CFG" "$TMP/h.cm" >/dev/null 2>&1 \
  || fail "-H numeric encode"
check_oid "$TMP/h.cm" ".1.3.6.1.2.1.140.1.2.11.0" "-H numeric"

# Custom symbolic OID (-H); sysDescr.0 is .1.3.6.1.2.1.1.1.0
"$DOCSIS" -H sysDescr.0 -p "$CFG" "$TMP/hs.cm" >/dev/null 2>&1 \
  || fail "-H symbolic encode"
check_oid "$TMP/hs.cm" ".1.3.6.1.2.1.1.1.0" "-H symbolic"

# Multiple MTA files with -m -na
cp "$CFG" "$TMP/m1.cfg"
cp "$CFG" "$TMP/m2.cfg"
"$DOCSIS" -m -na -p "$TMP/m1.cfg" "$TMP/m2.cfg" .cm >/dev/null 2>&1 \
  || fail "-m -na encode"
[ -f "$TMP/m1.cm" ] || fail "-m -na did not create m1.cm"
[ -f "$TMP/m2.cm" ] || fail "-m -na did not create m2.cm"
cmp -s "$TMP/m1.cm" "$TMP/na.cm" || fail "-m -na m1.cm differs from -na"
cmp -s "$TMP/m2.cm" "$TMP/na.cm" || fail "-m -na m2.cm differs from -na"

# Invalid -H must fail cleanly
if "$DOCSIS" -H not.a.real.oid -p "$CFG" "$TMP/bad.cm" >/dev/null 2>&1; then
  fail "invalid -H was accepted"
fi

# Over-long -H must fail cleanly
LONG=".1.3.6.1.4.1"
for ((i = 0; i < 60; i++)); do
  LONG="$LONG.4294967295"
done
if "$DOCSIS" -H "$LONG" -p "$CFG" "$TMP/long.cm" >/dev/null 2>&1; then
  fail "over-long -H was accepted"
fi

echo "MTA hash tests passed."
