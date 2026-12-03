#!/usr/bin/env bash
# add_to_select.sh — interactively add characters and stages to select.def
#
# Usage:
#   bash build/add_to_select.sh [GAME_DIR] [OPTIONS]
#
#   GAME_DIR        game folder to operate on
#                   (default: <repo>/../Ikemen_GO_game)
#   --apply         write the changes without the final confirmation
#   --dry-run, -n   only show the plan, never write
#   --addalldef     for a character folder with several valid defs, add ALL of
#                   them (default: only the def matching the folder name)
#   --no-color      plain output
#
# What it does:
#   1. Validate the entries already in select.def against chars/ and stages/.
#      Missing files are listed and you're asked whether to remove them.
#   2. Record what is already configured (characters by folder, stages by def)
#      so it is not added twice.
#   3. Scan chars/ and stages/ for new content and add it, grouped by the top
#      folder (author / game) with a "; <folder> characters|stages" header.
#        - characters: only the def whose name matches the folder
#          (e.g. chars/POTS/ryu_pots/ryu_pots.def); --addalldef adds every valid
#          def in the folder. A valid char def has "name =" and "st =".
#        - stages: a valid stage def has "name =". Versions of the same stage
#          (same def "name =", similar filename) are de-duplicated, keeping the
#          best one. Each stage gets a ";Tag <class>, <ratio>" comment.
#      Stage classes, best first:
#        TrueHD : zoomin <= 0.8            (true widescreen)
#        HD     : localcoord ~ 16:9 or 4:3
#        LowD   : no localcoord, no hires
#        HiRes  : MUGEN hires workaround (hires flag, no localcoord)
#   4. Print the full diff; confirm before writing (unless --dry-run/--apply).
#
# Requires: bash (3.2+), find, grep, sed, awk, sort, mktemp (no python).

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"
# Default game folder:
#  - if this script lives inside a game folder (a copy placed there as e.g.
#    add_to_select.command), use that folder;
#  - otherwise (script in <repo>/build) use ../Ikemen_GO_game.
if [ -f "$SCRIPT_DIR/data/select.def" ] && [ -d "$SCRIPT_DIR/chars" ] && [ -d "$SCRIPT_DIR/stages" ]; then
	DEFAULT_GAME="$SCRIPT_DIR"
else
	DEFAULT_GAME="$REPO_ROOT/../Ikemen_GO_game"
fi

GAME_DIR=""
APPLY=0
DRY=0
ADD_ALL_DEF=0
USE_COLOR=1

for arg in "$@"; do
	case "$arg" in
		--apply)      APPLY=1 ;;
		--dry-run|-n) DRY=1 ;;
		--addalldef)  ADD_ALL_DEF=1 ;;
		--no-color)   USE_COLOR=0 ;;
		-h|--help)    sed -n '2,36p' "$0"; exit 0 ;;
		-*)           echo "unknown option: $arg" >&2; exit 2 ;;
		*)            GAME_DIR="$arg" ;;
	esac
done
[ -n "$GAME_DIR" ] || GAME_DIR="$DEFAULT_GAME"

if [ "$USE_COLOR" -eq 1 ] && [ -t 1 ]; then
	C_RED=$'\033[31m'; C_GRN=$'\033[32m'; C_YEL=$'\033[33m'; C_DIM=$'\033[2m'; C_OFF=$'\033[0m'
else
	C_RED=""; C_GRN=""; C_YEL=""; C_DIM=""; C_OFF=""
fi
log()  { printf '%s\n' "$*"; }
info() { printf '%s%s%s\n' "$C_DIM" "$*" "$C_OFF"; }
warn() { printf '%s%s%s\n' "$C_YEL" "$*" "$C_OFF"; }
err()  { printf '%s%s%s\n' "$C_RED" "$*" "$C_OFF" >&2; }
ok()   { printf '%s%s%s\n' "$C_GRN" "$*" "$C_OFF"; }

# ---------------------------------------------------------------------------
# Sanity / paths
# ---------------------------------------------------------------------------
[ -d "$GAME_DIR" ]   || { err "game folder not found: $GAME_DIR"; exit 1; }
SELECT_DEF="$GAME_DIR/data/select.def"
CHARS_DIR="$GAME_DIR/chars"
STAGES_DIR="$GAME_DIR/stages"
[ -f "$SELECT_DEF" ] || { err "select.def not found: $SELECT_DEF"; exit 1; }
[ -d "$CHARS_DIR" ]  || { err "chars/ not found: $CHARS_DIR"; exit 1; }
[ -d "$STAGES_DIR" ] || { err "stages/ not found: $STAGES_DIR"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

log "==> Game folder : $GAME_DIR"
log "==> select.def  : $SELECT_DEF"
[ "$DRY" -eq 1 ] && log "==> DRY-RUN (nothing will be written)"
[ "$APPLY" -eq 1 ] && [ "$DRY" -eq 0 ] && log "==> --apply (writing without confirmation)"

ask() { # ask "<prompt>" -> 0=yes (reads stdin: the terminal when double-clicked)
	reply=""
	read -r -p "$1 " reply || true
	case "$reply" in [yY]|[yY][eE][sS]) return 0 ;; *) return 1 ;; esac
}

lower()  { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
norm_p() { printf '%s' "$1" | tr '\\' '/' | tr '[:upper:]' '[:lower:]'; }

# ---------------------------------------------------------------------------
# def helpers
# ---------------------------------------------------------------------------
def_value() { # <file> <key> -> value (comment stripped, quotes removed)
	grep -iE "^[[:space:]]*${2}[[:space:]]*=" "$1" 2>/dev/null | head -1 \
		| sed -E "s/^[^=]*=[[:space:]]*//; s/;.*$//; s/[[:space:]]+$//; s/^\"//; s/\"$//" || true
}
def_has()   { grep -qiE "^[[:space:]]*$1[[:space:]]*=" "$2" 2>/dev/null; }
is_char_def()  { def_has name "$1" && def_has st "$1"; }
is_stage_def() { def_has name "$1"; }

# classify_stage <file> -> "<class>|<priority>|<ratio>"
classify_stage() {
	f="$1"
	zoom="$(def_value "$f" zoomin)"; zoom="${zoom:-1}"
	loc="$(def_value "$f" localcoord)"; ratio=""
	if [ -n "$loc" ]; then
		w="${loc%%,*}"; h="${loc##*,}"; h="${h%%[; ]*}"
		w="$(printf '%s' "$w" | tr -dc '0-9')"; h="$(printf '%s' "$h" | tr -dc '0-9')"
		if [ -n "$w" ] && [ -n "$h" ] && [ "$h" -gt 0 ]; then
			ratio="$(awk -v w="$w" -v h="$h" 'BEGIN{printf "%.4f", w/h}')"
		fi
	fi
	is169=0; is43=0
	if [ -n "$ratio" ]; then
		is169="$(awk -v r="$ratio" 'BEGIN{print (r>1.70 && r<1.85)?1:0}')"
		is43="$(awk -v r="$ratio" 'BEGIN{print (r>1.27 && r<1.40)?1:0}')"
	fi
	if awk -v z="$zoom" 'BEGIN{exit !(z<=0.8)}'; then echo "TrueHD|5|16:9"; return; fi
	if [ -n "$loc" ]; then
		if [ "$is169" = 1 ]; then echo "HD|4|16:9"; return; fi
		if [ "$is43"  = 1 ]; then echo "HD|3|4:3";  return; fi
		echo "HD|3|$ratio"; return
	fi
	if def_has hires "$f"; then echo "HiRes|1|"; return; fi
	echo "LowD|2|"
}

stage_name_key() { def_value "$1" name | tr '[:upper:]' '[:lower:]' | tr -s ' ' | sed -E 's/^ //; s/ $//'; }
stage_file_key() {
	b="$(basename "$1")"; b="${b%.def}"
	b="$(printf '%s' "$b" | tr '[:upper:]' '[:lower:]' | tr -d "\"'")"
	b="$(printf '%s' "$b" | sed -E 's/([-_ ]?(16[_-]?9|4[_-]?3|tws|normal|meta|hires|hd|lowd|truehd))+$//')"
	printf '%s' "$b" | tr -dc 'a-z0-9'
}

# set membership helpers (temp-file backed, bash 3.2 safe)
set_add()  { printf '%s\n' "$2" >> "$1"; }
set_has()  { grep -Fqx -- "$2" "$1" 2>/dev/null; }

# ---------------------------------------------------------------------------
# Parse select.def (1-based line numbers, CR stripped)
# ---------------------------------------------------------------------------
sed -e 's/\r$//' "$SELECT_DEF" > "$TMP/lines.txt"
N="$(wc -l < "$TMP/lines.txt" | tr -d ' ')"
line_at() { sed -n "${1}p" "$TMP/lines.txt"; }

# section ranges
awk '
	/^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
		name=$0; sub(/^[[:space:]]*\[/,"",name); sub(/\][[:space:]]*$/,"",name);
		if (cur!="") end[cur]=NR-1;
		cur=name; start[cur]=NR+1; seen[cur]=1;
	}
	END { if (cur!="") end[cur]=NR; for (s in seen) print "SEC", s, start[s], end[s] }
' "$TMP/lines.txt" > "$TMP/sections.txt"

sec_start() { awk -v s="$1" '$1=="SEC" && $2==s {print $3}' "$TMP/sections.txt"; }
sec_end()   { awk -v s="$1" '$1=="SEC" && $2==s {print $4}' "$TMP/sections.txt"; }

CS="$(sec_start Characters)"; CE="$(sec_end Characters)"
SS="$(sec_start ExtraStages)"; SE="$(sec_end ExtraStages)"
[ -n "$CS" ] || { err "section [Characters] not found"; exit 1; }
[ -n "$SS" ] || { err "section [ExtraStages] not found"; exit 1; }

# existing entries: "<line>\t<path>" (path = text before first comma, trimmed)
extract_entries() { # <start> <end> <outfile>
	awk -v s="$1" -v e="$2" '
		function trim(x){ gsub(/^[[:space:]]+/,"",x); gsub(/[[:space:]]+$/,"",x); return x }
		NR>=s && NR<=e {
			l=$0
			if (l ~ /^[[:space:]]*$/) next
			if (l ~ /^[[:space:]]*;/) next
			ep=l; sub(/,.*/,"",ep); ep=trim(ep)
			printf "%d\t%s\n", NR, ep
		}
	' "$TMP/lines.txt" > "$3"
}
: > "$TMP/cfg_charfolders"     # normalized author/char already configured
: > "$TMP/cfg_stagepaths"      # normalized stages/<rel> already configured
: > "$TMP/cfg_stagenames"      # stage name keys already configured

# resolve helpers
resolve_char()  {
	case "$1" in randomselect|dummyslot|skipslot|skiprow|dummyrow) return 0 ;; esac
	local e="$1" c b
	for c in "$CHARS_DIR/$e" "$GAME_DIR/$e" "$CHARS_DIR/$e.def" "$GAME_DIR/$e.def"; do [ -f "$c" ] && { printf '%s' "$c"; return 0; }; done
	if [ -d "$CHARS_DIR/$e" ]; then
		b="$(basename "$e")"
		[ -f "$CHARS_DIR/$e/$b.def" ] && { printf '%s' "$CHARS_DIR/$e/$b.def"; return 0; }
		printf '%s' "$CHARS_DIR/$e"          # bare folder reference is valid
	fi
	return 0
}
resolve_stage() { local c; for c in "$GAME_DIR/$1" "$STAGES_DIR/$1"; do [ -f "$c" ] && { printf '%s' "$c"; return 0; }; done; return 0; }

# configured char "folder" from a select.def entry
cfg_char_folder() {
	local e; e="$(norm_p "$1")"
	case "$e" in *.def) printf '%s' "$(dirname "$e")" ;; *) printf '%s' "$e" ;; esac
}

# ---------------------------------------------------------------------------
# STEP 1 — validate existing entries
# ---------------------------------------------------------------------------
extract_entries "$CS" "$CE" "$TMP/ent_char"
extract_entries "$SS" "$SE" "$TMP/ent_stage"

REMOVE_FILE="$TMP/remove_lines"; : > "$REMOVE_FILE"

log ""
log "== Step 1: validate existing entries =="
validate() { # <sec> <entries-file>
	sec="$1"; file="$2"
	# loop input on fd 3 so prompts (which read stdin) don't consume the file
	while IFS="$(printf '\t')" read -r ln p <&3; do
		[ -n "$ln" ] || continue
		case "$p" in randomselect|dummyslot|skipslot|skiprow|dummyrow) continue ;; esac
		if [ "$sec" = Characters ]; then real="$(resolve_char "$p")"; else real="$(resolve_stage "$p")"; fi
		if [ -z "$real" ]; then
			warn "  MISSING [$sec] line $ln: $p"
			if [ "$DRY" -eq 1 ]; then set_add "$REMOVE_FILE" "$ln"; info "    -> (dry-run) would offer to remove";
			else ask "    remove this entry? (y/N)" && { set_add "$REMOVE_FILE" "$ln"; ok "    -> will remove"; } || info "    -> keep"; fi
		fi
	done 3< "$file"
}
validate Characters "$TMP/ent_char"
validate ExtraStages "$TMP/ent_stage"
[ -s "$REMOVE_FILE" ] || ok "  all existing entries resolve to real files."

is_removed() { set_has "$REMOVE_FILE" "$1"; }

# ---------------------------------------------------------------------------
# STEP 2 — record configured content (skip invalid entries being removed)
# ---------------------------------------------------------------------------
while IFS="$(printf '\t')" read -r ln p; do
	[ -n "$ln" ] || continue
	is_removed "$ln" && continue
	set_add "$TMP/cfg_charfolders" "$(cfg_char_folder "$p")"
done < "$TMP/ent_char"

while IFS="$(printf '\t')" read -r ln p; do
	[ -n "$ln" ] || continue
	is_removed "$ln" && continue
	set_add "$TMP/cfg_stagepaths" "$(norm_p "$p")"
	real="$(resolve_stage "$p")"
	[ -n "$real" ] && set_add "$TMP/cfg_stagenames" "$(stage_name_key "$real")||$(stage_file_key "$real")"
done < "$TMP/ent_stage"

# ---------------------------------------------------------------------------
# STEP 3a — characters
# ---------------------------------------------------------------------------
: > "$TMP/new_chars"        # "<author>\t<entry>"
skipped_chars=0

# char folders = dirs under chars/ (depth 1 or 2) that contain *.def
find "$CHARS_DIR" -mindepth 2 -maxdepth 2 -type d 2>/dev/null | sort > "$TMP/chardirs"
# also depth-1 folds that directly contain defs (author-less)
find "$CHARS_DIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | while read -r d; do
	find "$d" -maxdepth 1 -type f -iname '*.def' 2>/dev/null | grep -q . && printf '%s\n' "$d" || true
done | sort -u >> "$TMP/chardirs"

while IFS= read -r d; do
	[ -n "$d" ] || continue
	rel="${d#$CHARS_DIR/}"
	case "$rel" in */*) author="${rel%%/*}" ;; *) author="(root)" ;; esac
	folder="$(norm_p "$rel")"
	if set_has "$TMP/cfg_charfolders" "$folder"; then skipped_chars=$((skipped_chars+1)); continue; fi
	# valid defs
	: > "$TMP/cdefs"
	while IFS= read -r df; do is_char_def "$df" && printf '%s\n' "$df" >> "$TMP/cdefs"; done < <(find "$d" -maxdepth 1 -type f -iname '*.def' 2>/dev/null | sort)
	n="$(wc -l < "$TMP/cdefs" | tr -d ' ')"
	[ "$n" -ge 1 ] || continue
	charfolder="$(basename "$d")"
	: > "$TMP/chosen"
	if [ "$ADD_ALL_DEF" -eq 1 ]; then
		cp "$TMP/cdefs" "$TMP/chosen"
	else
		while IFS= read -r df; do
			b="$(basename "$df" .def)"
			[ "$(norm_p "$b")" = "$(norm_p "$charfolder")" ] && printf '%s\n' "$df" >> "$TMP/chosen"
		done < "$TMP/cdefs"
		if [ ! -s "$TMP/chosen" ]; then
			if [ "$n" -eq 1 ]; then head -1 "$TMP/cdefs" > "$TMP/chosen"
			else warn "  char folder '$rel' has $n defs, none matches the folder name -> skipped (use --addalldef)"; skipped_chars=$((skipped_chars+1)); continue; fi
		fi
	fi
	while IFS= read -r df; do
		entry="${df#$CHARS_DIR/}"
		printf '%s\t%s\n' "$author" "$entry" >> "$TMP/new_chars"
	done < "$TMP/chosen"
done < "$TMP/chardirs"

# ---------------------------------------------------------------------------
# STEP 3b — stages
# ---------------------------------------------------------------------------
: > "$TMP/stage_cand"   # "namekey\tfilekey\tpri\tclass\tratio\trel"
while IFS= read -r f; do
	is_stage_def "$f" || continue
	rel="${f#$STAGES_DIR/}"
	cfgkey="$(norm_p "stages/$rel")"
	set_has "$TMP/cfg_stagepaths" "$cfgkey" && continue
	composite="$(stage_name_key "$f")||$(stage_file_key "$f")"
	set_has "$TMP/cfg_stagenames" "$composite" && continue
	cls="$(classify_stage "$f")"
	pri="$(printf '%s' "$cls" | cut -d'|' -f2)"
	cname="$(printf '%s' "$cls" | cut -d'|' -f1)"
	ratio="$(printf '%s' "$cls" | cut -d'|' -f3)"
	nk="$(stage_name_key "$f")"; [ -n "$nk" ] || nk="-"
	fk="$(stage_file_key "$f")"; [ -n "$fk" ] || fk="-"
	[ -n "$cname" ] || cname="-"
	[ -n "$ratio" ] || ratio="-"
	printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$nk" "$fk" "$pri" "$cname" "$ratio" "$rel" >> "$TMP/stage_cand"
done < <(find "$STAGES_DIR" -type f -iname '*.def' 2>/dev/null | sort)

# keep best priority per (namekey,filekey)
: > "$TMP/new_stages"   # "<folder>\t<line>"
sort -t"$(printf '\t')" -k1,1 -k2,2 -k3,3nr "$TMP/stage_cand" \
| awk -F'\t' '
	{ k=$1"||"$2; if (!(k in seen)) { seen[k]=1; print } }
' > "$TMP/stage_best"

while IFS="$(printf '\t')" read -r nk fk pri cname ratio rel; do
	[ -n "$rel" ] || continue
	folder="${rel%%/*}"; [ "$folder" = "$rel" ] && folder="(root)"
	tag=";Tag ${cname}"
	[ "$ratio" != "-" ] && tag=";Tag ${cname}, ${ratio}"
	printf '%s\tstages/%s %s\n' "$folder" "$rel" "$tag" >> "$TMP/new_stages"
done < "$TMP/stage_best"

# ---------------------------------------------------------------------------
# Build blocks (sorted by folder)
# ---------------------------------------------------------------------------
sort -u "$TMP/new_chars" > "$TMP/new_chars_s"
sort -u "$TMP/new_stages" > "$TMP/new_stages_s"

build_block() { # <file> <label> [skiprow]
	file="$1"; label="$2"; sk="${3:-0}"
	[ -s "$file" ] || return 0
	printf '\n'
	cut -f1 "$file" | sort -u \
		| awk '{ print ($0=="(root)") ? "1\t"$0 : "0\t"$0 }' | sort | cut -f2- | {
		first=1
		while IFS= read -r folder; do
			[ "$first" = 1 ] || printf '\n'
			first=0
			if [ "$sk" = 1 ]; then printf 'skiprow\n'; fi
			printf '; %s %s\n' "$folder" "$label"
			awk -F'\t' -v fo="$folder" '$1==fo {print $2}' "$file"
		done
	}
}
CHAR_BLOCK="$(build_block "$TMP/new_chars_s" characters 1)"
STAGE_BLOCK="$(build_block "$TMP/new_stages_s" stages 0)"

if [ "${DEBUG:-0}" = 1 ]; then rm -rf /tmp/addsel_dbg; cp -R "$TMP" /tmp/addsel_dbg 2>/dev/null || true; info "debug: temp copied to /tmp/addsel_dbg"; fi

# ---------------------------------------------------------------------------
# STEP 4 — plan + confirm
# ---------------------------------------------------------------------------
log ""
log "== Plan =="
if [ -s "$REMOVE_FILE" ]; then
	c="$(wc -l < "$REMOVE_FILE" | tr -d ' ')"
	log "${C_RED}Remove $c invalid entr(y|ies):${C_OFF}"
	while IFS= read -r ln; do log "  - [$ln] $(line_at "$ln")"; done < "$REMOVE_FILE"
else
	info "Remove: (none)"
fi
log ""
if [ -n "$CHAR_BLOCK" ]; then log "${C_GRN}Add characters:${C_OFF}"; printf '%s\n' "$CHAR_BLOCK" | sed 's/^/  /'; else info "Add characters: (none)"; fi
log ""
if [ -n "$STAGE_BLOCK" ]; then log "${C_GRN}Add stages:${C_OFF}"; printf '%s\n' "$STAGE_BLOCK" | sed 's/^/  /'; else info "Add stages: (none)"; fi
log ""
info "(skipped $skipped_chars already-configured character folder(s))"

if [ -z "$CHAR_BLOCK" ] && [ -z "$STAGE_BLOCK" ] && [ ! -s "$REMOVE_FILE" ]; then
	ok "Nothing to do."; exit 0
fi

if [ "$DRY" -eq 1 ] && [ "$APPLY" -eq 0 ]; then log ""; ok "(dry-run) no changes written."; exit 0; fi
if [ "$APPLY" -eq 0 ]; then
	log ""
	ask "Type 'yes' to apply these changes to select.def (anything else aborts):" || { info "aborted — nothing written."; exit 0; }
fi

# ---------------------------------------------------------------------------
# Write (remove lines + insert blocks at end of each section)
# ---------------------------------------------------------------------------
cp -p "$SELECT_DEF" "$SELECT_DEF.bak"
{ [ -n "$CHAR_BLOCK" ] && printf '%s\n' "$CHAR_BLOCK" || :; } > "$TMP/char_block"
{ [ -n "$STAGE_BLOCK" ] && printf '%s\n' "$STAGE_BLOCK" || :; } > "$TMP/stage_block"

# insert after the LAST content line of each section (not at the section end
# marker, which may be a trailing comment/blank before the next [section])
sec_last_content() { awk -v s="$1" -v e="$2" '
	NR>=s && NR<=e { if ($0 !~ /^[[:space:]]*$/ && $0 !~ /^[[:space:]]*;/) last=NR }
	END { if (last!="") print last }' "$TMP/lines.txt"; }
CHAR_INS="$(sec_last_content "$CS" "$CE")"; [ -n "$CHAR_INS" ] || CHAR_INS=$((CS-1))
STAGE_INS="$(sec_last_content "$SS" "$SE")"; [ -n "$STAGE_INS" ] || STAGE_INS=$((SS-1))

awk -v ci="$CHAR_INS" -v si="$STAGE_INS" -v cblk="$TMP/char_block" -v sblk="$TMP/stage_block" -v rem="$REMOVE_FILE" '
	BEGIN {
		while ((getline ln < rem) > 0) removed[ln]=1
		while ((getline l < cblk) > 0) c[++nc]=l
		while ((getline l < sblk) > 0) s[++ns]=l
	}
	{
		if (NR in removed) next
		print
		if (NR==ci) for (i=1;i<=nc;i++) print c[i]
		if (NR==si) for (i=1;i<=ns;i++) print s[i]
	}
' "$TMP/lines.txt" > "$TMP/out"

mv "$TMP/out" "$SELECT_DEF"
ok "Done. select.def updated (backup: $(basename "$SELECT_DEF").bak)"
