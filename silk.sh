#!/usr/bin/env bash
# silk - recursive string search
# Usage: silk "pattern" [directory] [options]

set -euo pipefail

SILK_HISTORY="${SILK_HISTORY:-$HOME/.silk_history}"
SILK_CONFIG="${SILK_CONFIG:-$HOME/.silkrc}"
SILK_HISTORY_MAX=100

# ── colors ────────────────────────────────────────────────────────────────────
BOLD='\033[1m'
DIM='\033[2m'
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BLUE='\033[0;34m'
RESET='\033[0m'

# ── color helper ──────────────────────────────────────────────────────────────
c() { local col="$1"; shift; [[ "$NO_COLOR" == true ]] && printf '%s' "$*" || printf '%b%s%b' "$col" "$*" "$RESET"; }

# ── help ──────────────────────────────────────────────────────────────────────
usage() {
  echo -e "${BOLD}silk${RESET} — recursive string search"
  echo
  echo -e "  ${CYAN}silk${RESET} ${YELLOW}<pattern>${RESET} [${MAGENTA}directory${RESET}] [options]"
  echo
  echo -e "  ${BOLD}Match control:${RESET}"
  echo -e "    ${YELLOW}-W,  --word${RESET}           whole word only"
  echo -e "    ${YELLOW}-i,  --ignore-case${RESET}    case-insensitive"
  echo -e "    ${YELLOW}-r,  --regex${RESET}           pattern is a full regex (default: regex, but explicit)"
  echo -e "    ${YELLOW}-F,  --literal${RESET}         treat pattern as plain fixed string (no regex)"
  echo -e "    ${YELLOW}-m,  --multiline${RESET}        match across multiple lines (uses pcregrep if available)"
  echo -e "    ${YELLOW}-C,  --context N${RESET}       N lines above and below each match"
  echo -e "    ${YELLOW}-A,  --after N${RESET}         N lines after each match"
  echo -e "    ${YELLOW}-B,  --before N${RESET}        N lines before each match"
  echo
  echo -e "  ${BOLD}File filtering:${RESET}"
  echo -e "    ${YELLOW}-e,  --ext EXT${RESET}         only search files with extension (repeatable)"
  echo -e "    ${YELLOW}     --hidden${RESET}           include hidden files and directories"
  echo -e "    ${YELLOW}-excludeDir${RESET}             exclude directory by name (repeatable)"
  echo
  echo -e "  ${BOLD}Output:${RESET}"
  echo -e "    ${YELLOW}     --files${RESET}            only print filenames with matches"
  echo -e "    ${YELLOW}     --count${RESET}            print match count per file"
  echo -e "    ${YELLOW}     --max N${RESET}            stop after N total matches"
  echo -e "    ${YELLOW}     --no-color${RESET}         plain output (for piping)"
  echo -e "    ${YELLOW}     --json${RESET}             output results as JSON"
  echo -e "    ${YELLOW}     --relative${RESET}         print paths relative to search dir"
  echo -e "    ${YELLOW}     --unique${RESET}           deduplicate identical match content"
  echo -e "    ${YELLOW}     --sort name|matches|size${RESET}  sort results by file"
  echo
  echo -e "  ${BOLD}Actions:${RESET}"
  echo -e "    ${YELLOW}     --replace STR${RESET}      replace matches with STR"
  echo -e "    ${YELLOW}     --dry-run${RESET}          show what --replace would change (no writes)"
  echo -e "    ${YELLOW}     --backup${RESET}           write .silk.bak before replacing"
  echo -e "    ${YELLOW}     --confirm-each${RESET}     prompt per file during replace"
  echo -e "    ${YELLOW}     --git${RESET}              only search git-tracked files"
  echo -e "    ${YELLOW}     --open${RESET}             open all matched files in \$EDITOR or code"
  echo -e "    ${YELLOW}     --watch${RESET}            re-run search on file changes (needs inotifywait)"
  echo
  echo -e "  ${BOLD}History & config:${RESET}"
  echo -e "    ${YELLOW}     --history${RESET}          show recent searches"
  echo -e "    ${YELLOW}     --config${RESET}           show current config (~/.silkrc)"
  echo
  echo -e "  ${BOLD}Config file (~/.silkrc):${RESET}"
  echo -e "    ${DIM}One flag per line, e.g:${RESET}"
  echo -e "    ${DIM}  --no-color${RESET}"
  echo -e "    ${DIM}  -node_modules${RESET}"
  echo -e "    ${DIM}  -dist${RESET}"
  echo -e "    ${DIM}  -build${RESET}"
  exit 0
}

# ── defaults ──────────────────────────────────────────────────────────────────
PATTERN=""
SEARCH_DIR="$(pwd)"
EXCLUDES=()
EXTENSIONS=()
WHOLE_WORD=false
IGNORE_CASE=false
LITERAL=false
MULTILINE=false
SHOW_HIDDEN=false
FILES_ONLY=false
COUNT_ONLY=false
MAX_MATCHES=0
NO_COLOR=false
JSON=false
RELATIVE=false
UNIQUE=false
SORT_BY=""
REPLACE_STR=""
DO_REPLACE=false
DRY_RUN=false
BACKUP=false
CONFIRM_EACH=false
USE_GIT=false
DO_OPEN=false
DO_WATCH=false
CONTEXT_LINES=0
AFTER_LINES=0
BEFORE_LINES=0
SHOW_HISTORY=false
SHOW_CONFIG=false

# ── load config ───────────────────────────────────────────────────────────────
CONFIG_ARGS=()
if [[ -f "$SILK_CONFIG" ]]; then
  while IFS= read -r cline; do
    [[ -z "$cline" || "$cline" == \#* ]] && continue
    CONFIG_ARGS+=("$cline")
  done < "$SILK_CONFIG"
fi

# ── parse args (config first, then cli — cli wins) ────────────────────────────
parse_args() {
  local src=("$@")
  local i=0
  while [[ $i -lt ${#src[@]} ]]; do
    local a="${src[$i]}"
    case "$a" in
      -h|--help)        usage ;;
      -W|--word)        WHOLE_WORD=true ;;
      -i|--ignore-case) IGNORE_CASE=true ;;
      -r|--regex)       LITERAL=false ;;
      -F|--literal)     LITERAL=true ;;
      -m|--multiline)   MULTILINE=true ;;
      --hidden)         SHOW_HIDDEN=true ;;
      --files)          FILES_ONLY=true ;;
      --count)          COUNT_ONLY=true ;;
      --no-color)       NO_COLOR=true ;;
      --json)           JSON=true ;;
      --relative)       RELATIVE=true ;;
      --unique)         UNIQUE=true ;;
      --git)            USE_GIT=true ;;
      --open)           DO_OPEN=true ;;
      --watch)          DO_WATCH=true ;;
      --dry-run)        DRY_RUN=true ;;
      --backup)         BACKUP=true ;;
      --confirm-each)   CONFIRM_EACH=true ;;
      --history)        SHOW_HISTORY=true ;;
      --config)         SHOW_CONFIG=true ;;
      -C|--context)     (( i++ )); CONTEXT_LINES="${src[$i]}" ;;
      -A|--after)       (( i++ )); AFTER_LINES="${src[$i]}" ;;
      -B|--before)      (( i++ )); BEFORE_LINES="${src[$i]}" ;;
      -e|--ext)         (( i++ )); EXTENSIONS+=("${src[$i]#.}") ;;
      --max)            (( i++ )); MAX_MATCHES="${src[$i]}" ;;
      --replace)        (( i++ )); REPLACE_STR="${src[$i]}"; DO_REPLACE=true ;;
      --sort)           (( i++ )); SORT_BY="${src[$i]}" ;;
      -*)               EXCLUDES+=("${a#-}") ;;
      *)
        if [[ -z "$PATTERN" ]]; then
          PATTERN="$a"
        else
          SEARCH_DIR="$a"
        fi
        ;;
    esac
    (( i++ )) || true
  done
}

# Parse config then CLI (CLI values will overwrite)
[[ ${#CONFIG_ARGS[@]} -gt 0 ]] && parse_args "${CONFIG_ARGS[@]}"

if [[ $# -eq 0 ]] && [[ "$SHOW_HISTORY" == false ]] && [[ "$SHOW_CONFIG" == false ]]; then
  usage
fi

parse_args "$@"

SEARCH_DIR="$(realpath "$SEARCH_DIR" 2>/dev/null || echo "$SEARCH_DIR")"

# ── history/config commands ───────────────────────────────────────────────────
if [[ "$SHOW_CONFIG" == true ]]; then
  echo -e "$(c $BOLD 'silk config') $(c $DIM "($SILK_CONFIG)")"
  if [[ -f "$SILK_CONFIG" ]]; then
    while IFS= read -r line; do
      [[ "$line" == \#* || -z "$line" ]] && echo -e "  $(c $DIM "$line")" || echo -e "  $(c $YELLOW "$line")"
    done < "$SILK_CONFIG"
  else
    echo -e "  $(c $DIM 'no config file found — create ~/.silkrc to set defaults')"
  fi
  exit 0
fi

if [[ "$SHOW_HISTORY" == true ]]; then
  echo -e "$(c $BOLD 'silk history') $(c $DIM "($SILK_HISTORY)")"
  if [[ -f "$SILK_HISTORY" ]]; then
    local_n=0
    while IFS= read -r line; do
      (( local_n++ )) || true
      echo -e "  $(c $DIM "$local_n")  $(c $CYAN "$line")"
    done < <(tail -n 20 "$SILK_HISTORY")
  else
    echo -e "  $(c $DIM 'no history yet')"
  fi
  exit 0
fi

# ── validate ──────────────────────────────────────────────────────────────────
if [[ -z "$PATTERN" ]]; then
  echo -e "${RED}error:${RESET} no pattern given" >&2; exit 1
fi
if [[ ! -d "$SEARCH_DIR" ]]; then
  echo -e "${RED}error:${RESET} directory not found: ${BOLD}$SEARCH_DIR${RESET}" >&2; exit 1
fi
if [[ "$USE_GIT" == true ]] && ! git -C "$SEARCH_DIR" rev-parse --git-dir &>/dev/null; then
  echo -e "${RED}error:${RESET} ${BOLD}$SEARCH_DIR${RESET} is not inside a git repository" >&2; exit 1
fi

# ── save to history ───────────────────────────────────────────────────────────
save_history() {
  local entry="silk $*"
  mkdir -p "$(dirname "$SILK_HISTORY")"
  echo "$entry" >> "$SILK_HISTORY"
  # Trim to max lines
  if [[ -f "$SILK_HISTORY" ]]; then
    local lines; lines=$(wc -l < "$SILK_HISTORY")
    if [[ $lines -gt $SILK_HISTORY_MAX ]]; then
      tail -n "$SILK_HISTORY_MAX" "$SILK_HISTORY" > "${SILK_HISTORY}.tmp" && mv "${SILK_HISTORY}.tmp" "$SILK_HISTORY"
    fi
  fi
}
save_history "$@"

# ── path helper ───────────────────────────────────────────────────────────────
display_path() {
  local p="$1"
  if [[ "$RELATIVE" == true ]]; then
    echo "${p#$SEARCH_DIR/}"
  else
    echo "$p"
  fi
}

# ── build grep/pcregrep args ──────────────────────────────────────────────────
build_grep_args() {
  local args=("-rn" "--color=never")
  [[ "$WHOLE_WORD"    == true ]] && args+=("-w")
  [[ "$IGNORE_CASE"   == true ]] && args+=("-i")
  [[ "$LITERAL"       == true ]] && args+=("-F")
  [[ "$SHOW_HIDDEN"   == false ]] && args+=("--exclude-dir=.*")
  [[ "$FILES_ONLY"    == true ]] && args+=("-l")
  [[ "$COUNT_ONLY"    == true ]] && args+=("-c")
  [[ "$CONTEXT_LINES" -gt 0   ]] && args+=("-C" "$CONTEXT_LINES")
  [[ "$AFTER_LINES"   -gt 0   ]] && args+=("-A" "$AFTER_LINES")
  [[ "$BEFORE_LINES"  -gt 0   ]] && args+=("-B" "$BEFORE_LINES")
  for excl in "${EXCLUDES[@]}"; do args+=("--exclude-dir=$excl"); done
  for ext  in "${EXTENSIONS[@]}"; do args+=("--include=*.${ext}"); done
  printf '%s\0' "${args[@]}"
}

build_git_args() {
  local args=("-n" "--no-color")
  [[ "$WHOLE_WORD"    == true ]] && args+=("-w")
  [[ "$IGNORE_CASE"   == true ]] && args+=("-i")
  [[ "$LITERAL"       == true ]] && args+=("-F")
  [[ "$CONTEXT_LINES" -gt 0   ]] && args+=("-C" "$CONTEXT_LINES")
  [[ "$AFTER_LINES"   -gt 0   ]] && args+=("-A" "$AFTER_LINES")
  [[ "$BEFORE_LINES"  -gt 0   ]] && args+=("-B" "$BEFORE_LINES")
  [[ "$FILES_ONLY"    == true ]] && args+=("-l")
  [[ "$COUNT_ONLY"    == true ]] && args+=("-c")
  printf '%s\0' "${args[@]}"
  if [[ ${#EXTENSIONS[@]} -gt 0 ]]; then
    printf '%s\0' "--"
    for ext in "${EXTENSIONS[@]}"; do printf '*.%s\0' "$ext"; done
  fi
}

# ── run search ────────────────────────────────────────────────────────────────
run_search() {
  if [[ "$MULTILINE" == true ]]; then
    if command -v pcregrep &>/dev/null; then
      local pcre_args=("-rMn")
      [[ "$IGNORE_CASE" == true ]] && pcre_args+=("-i")
      for excl in "${EXCLUDES[@]}"; do pcre_args+=("--exclude-dir=$excl"); done
      pcregrep "${pcre_args[@]}" "$PATTERN" "$SEARCH_DIR" 2>/dev/null || true
    else
      echo -e "${YELLOW}warning:${RESET} --multiline needs pcregrep (apt install pcregrep). Falling back to grep." >&2
      _grep_search
    fi
  elif [[ "$USE_GIT" == true ]]; then
    local -a gargs
    while IFS= read -r -d '' a; do gargs+=("$a"); done < <(build_git_args)
    git -C "$SEARCH_DIR" grep "${gargs[@]}" "$PATTERN" 2>/dev/null || true
  else
    _grep_search
  fi
}

_grep_search() {
  local -a gargs
  while IFS= read -r -d '' a; do gargs+=("$a"); done < <(build_grep_args)
  grep "${gargs[@]}" -- "$PATTERN" "$SEARCH_DIR" 2>/dev/null || true
}

# ── highlight ─────────────────────────────────────────────────────────────────
highlight() {
  if [[ "$NO_COLOR" == true || "$JSON" == true ]]; then echo "$1"; return; fi
  local esc_pat
  if [[ "$LITERAL" == true ]]; then
    esc_pat=$(printf '%s' "$PATTERN" | sed 's/[.[\*^$]/\\&/g')
  else
    esc_pat="$PATTERN"
  fi
  echo "$1" | sed "s/${esc_pat}/$(printf "${MAGENTA}${BOLD}")&$(printf "${RESET}")/g"
}

# ── normalise path (git grep returns relative paths) ─────────────────────────
abs_path() {
  local p="$1"
  [[ "$p" == /* ]] && echo "$p" || echo "$SEARCH_DIR/$p"
}

# ── collect & sort results ────────────────────────────────────────────────────
# Returns lines of: ABSPATH:LINENUM:CONTENT
collect_results() {
  local raw; raw="$(run_search)"
  [[ -z "$raw" ]] && return

  # Normalise git relative paths to absolute
  if [[ "$USE_GIT" == true ]]; then
    raw=$(echo "$raw" | awk -v base="$SEARCH_DIR" '
      /^[^\/]/ && /:[0-9]+:/ { print base "/" $0; next }
      { print }
    ')
  fi

  if [[ -n "$SORT_BY" ]]; then
    case "$SORT_BY" in
      name)
        echo "$raw" | sort -t: -k1,1 ;;
      matches)
        # Count per file then reorder
        echo "$raw" | awk -F: '
          { lines[NR]=$0; file=$1; counts[file]++ }
          END {
            # build sorted file list by count desc
            for (f in counts) print counts[f] "\t" f
          }
        ' | sort -rn | awk -F'\t' '{ print $2 }' | while read -r f; do
            echo "$raw" | grep "^${f}:"
          done ;;
      size)
        echo "$raw" | awk -F: '{ print $1 }' | sort -u | while read -r f; do
          echo "$(wc -c < "$f" 2>/dev/null || echo 0) $f"
        done | sort -rn | awk '{ print $2 }' | while read -r f; do
          echo "$raw" | grep "^${f}:"
        done ;;
      *) echo "$raw" ;;
    esac
  else
    echo "$raw"
  fi
}

# ── header ────────────────────────────────────────────────────────────────────
print_header() {
  [[ "$JSON" == true ]] && return
  local modes=()
  [[ "$WHOLE_WORD"    == true ]] && modes+=("whole-word")
  [[ "$IGNORE_CASE"   == true ]] && modes+=("case-insensitive")
  [[ "$LITERAL"       == true ]] && modes+=("literal")
  [[ "$MULTILINE"     == true ]] && modes+=("multiline")
  [[ "$USE_GIT"       == true ]] && modes+=("git-tracked")
  [[ "$SHOW_HIDDEN"   == true ]] && modes+=("including hidden")
  [[ "$UNIQUE"        == true ]] && modes+=("unique")
  [[ ${#EXTENSIONS[@]} -gt 0  ]] && modes+=("*.${EXTENSIONS[*]}")
  [[ "$MAX_MATCHES"   -gt 0   ]] && modes+=("max $MAX_MATCHES")
  [[ -n "$SORT_BY"            ]] && modes+=("sort:$SORT_BY")

  echo -e "$(c $BOLD 'silk')  $(c $DIM 'pattern:') $(c $YELLOW "$PATTERN")  $(c $DIM 'in:') $(c $CYAN "$(display_path "$SEARCH_DIR")")"
  [[ ${#modes[@]}    -gt 0 ]] && echo -e "  $(c $DIM 'mode:') $(c $BLUE "${modes[*]}")"
  [[ ${#EXCLUDES[@]} -gt 0 ]] && echo -e "  $(c $DIM 'excluding:') $(c $RED "${EXCLUDES[*]}")"
  [[ "$NO_COLOR" == true ]] \
    && printf '%s\n' "────────────────────────────────────────────────────────────────" \
    || echo -e "${DIM}────────────────────────────────────────────────────────────────${RESET}"
}

# ── output modes ──────────────────────────────────────────────────────────────
do_files_only() {
  local count=0
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    local file; file="$(abs_path "${line%%:*}")"
    echo -e "  $(c $GREEN "$(display_path "$file")")"
    (( count++ )) || true
  done < <(run_search)
  echo
  echo -e "  $(c $BOLD "$count") $(c $DIM 'file(s) with matches')"
  echo
}

do_count() {
  local total=0
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    local file; file="$(abs_path "${line%%:*}")"
    local cnt="${line##*:}"
    echo -e "  $(c $GREEN "$(display_path "$file")")  $(c $BOLD "$cnt")"
    (( total += cnt )) || true
  done < <(run_search)
  echo
  echo -e "  $(c $DIM 'total:') $(c $BOLD "$total")"
  echo
}

do_json() {
  local results="[]"
  local current_file=""
  local match_count=0
  declare -A seen_content

  echo "{"
  printf '  "pattern": %s,\n' "$(printf '%s' "$PATTERN" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')"
  printf '  "directory": %s,\n' "$(printf '%s' "$SEARCH_DIR" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')"
  echo '  "matches": ['

  local first_match=true
  while IFS= read -r line; do
    [[ -z "$line" || "$line" == "--" ]] && continue
    local file linenum content
    if [[ "$line" =~ ^([^:]+):([0-9]+):(.*)$ ]]; then
      file="$(abs_path "${BASH_REMATCH[1]}")"
      linenum="${BASH_REMATCH[2]}"
      content="${BASH_REMATCH[3]}"
    else
      continue
    fi

    if [[ "$UNIQUE" == true ]]; then
      [[ -n "${seen_content[$content]+_}" ]] && continue
      seen_content[$content]=1
    fi

    [[ "$first_match" == false ]] && echo ","
    first_match=false
    local jfile jcontent
    jfile="$(printf '%s' "$file" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()), end="")')"
    jcontent="$(printf '%s' "$content" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()), end="")')"
    printf '    {"file": %s, "line": %s, "content": %s}' "$jfile" "$linenum" "$jcontent"
    (( match_count++ )) || true
    [[ "$MAX_MATCHES" -gt 0 && $match_count -ge $MAX_MATCHES ]] && break
  done < <(collect_results)

  echo
  echo "  ]"
  echo "}"
}

do_replace() {
  local raw; raw="$(run_search)"
  if [[ -z "$raw" ]]; then
    echo -e "  $(c $DIM 'no matches found')"; return
  fi

  local files=()
  while IFS= read -r f; do files+=("$(abs_path "$f")"); done \
    < <(echo "$raw" | cut -d: -f1 | sort -u)

  if [[ "$DRY_RUN" == true ]]; then
    echo -e "  $(c $YELLOW '[dry-run]') $(c $BOLD "\"$PATTERN\"") → $(c $GREEN "\"$REPLACE_STR\"")"
    echo
    for f in "${files[@]}"; do
      echo -e "  $(c $CYAN "$(display_path "$f")")"
      grep -n "$PATTERN" "$f" 2>/dev/null | while IFS= read -r match; do
        local lnum="${match%%:*}"
        local orig="${match#*:}"
        local new; new=$(echo "$orig" | sed "s/${PATTERN}/${REPLACE_STR}/g")
        echo -e "    $(c $DIM "$lnum")  $(c $RED "$orig")"
        echo -e "    $(c $DIM "$lnum")  $(c $GREEN "$new")"
      done
      echo
    done
    return
  fi

  echo -e "  $(c $YELLOW 'replace') $(c $BOLD "\"$PATTERN\"") $(c $DIM 'with') $(c $GREEN "\"$REPLACE_STR\"") $(c $DIM "in ${#files[@]} file(s)")"
  for f in "${files[@]}"; do echo -e "    $(c $CYAN "$(display_path "$f")")"; done
  echo

  if [[ "$CONFIRM_EACH" == false ]]; then
    printf '  Proceed? [y/N] '; read -r confirm
    [[ "$confirm" != "y" && "$confirm" != "Y" ]] && { echo -e "  $(c $DIM 'aborted')"; return; }
  fi

  local changed=0
  for f in "${files[@]}"; do
    if [[ "$CONFIRM_EACH" == true ]]; then
      printf '  Replace in %s? [y/N] ' "$(display_path "$f")"; read -r fc
      [[ "$fc" != "y" && "$fc" != "Y" ]] && { echo -e "  $(c $DIM "skipped")"; continue; }
    fi
    if [[ "$BACKUP" == true ]]; then
      cp "$f" "${f}.silk.bak" && echo -e "  $(c $DIM "backup: ${f}.silk.bak")"
    fi
    if sed -i "s/${PATTERN}/${REPLACE_STR}/g" "$f" 2>/dev/null; then
      echo -e "  $(c $GREEN '✓') $(c $DIM "$(display_path "$f")")"
      (( changed++ )) || true
    else
      echo -e "  $(c $RED '✗') $(c $DIM "failed: $(display_path "$f")")"
    fi
  done
  echo
  echo -e "  $(c $BOLD "$changed") $(c $DIM 'file(s) updated')"
}

do_open() {
  local files=()
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    files+=("$(abs_path "${line%%:*}")")
  done < <(run_search | cut -d: -f1 | sort -u)

  if [[ ${#files[@]} -eq 0 ]]; then
    echo -e "  $(c $DIM 'no matches — nothing to open')"; return
  fi

  local editor="${EDITOR:-}"
  if command -v code &>/dev/null; then
    echo -e "  $(c $DIM "opening ${#files[@]} file(s) in VSCode...")"
    code "${files[@]}"
  elif [[ -n "$editor" ]]; then
    echo -e "  $(c $DIM "opening ${#files[@]} file(s) in $editor...")"
    "$editor" "${files[@]}"
  else
    echo -e "  $(c $RED 'error:') set \$EDITOR or install VSCode (code)" >&2
  fi
}

do_watch() {
  if ! command -v inotifywait &>/dev/null; then
    echo -e "$(c $RED 'error:') --watch requires inotifywait (apt install inotify-tools)" >&2
    exit 1
  fi
  echo -e "$(c $DIM "watching") $(c $CYAN "$SEARCH_DIR") $(c $DIM '— press Ctrl+C to stop')"
  echo
  # Run once immediately
  "$0" "$PATTERN" "$SEARCH_DIR" "${CONFIG_ARGS[@]}" $(
    [[ "$WHOLE_WORD"  == true ]] && echo "--word"
    [[ "$IGNORE_CASE" == true ]] && echo "--ignore-case"
    [[ "$LITERAL"     == true ]] && echo "--literal"
    [[ "$RELATIVE"    == true ]] && echo "--relative"
    [[ "$NO_COLOR"    == true ]] && echo "--no-color"
    for e in "${EXTENSIONS[@]}"; do echo "-e $e"; done
    for x in "${EXCLUDES[@]}";   do echo "-$x"; done
  ) 2>/dev/null || true

  while inotifywait -rqe modify,create,delete,move "$SEARCH_DIR" 2>/dev/null; do
    clear
    echo -e "$(c $DIM "$(date '+%H:%M:%S')  change detected — re-running...")"
    echo
    "$0" "$PATTERN" "$SEARCH_DIR" $(
      [[ "$WHOLE_WORD"  == true ]] && echo "--word"
      [[ "$IGNORE_CASE" == true ]] && echo "--ignore-case"
      [[ "$LITERAL"     == true ]] && echo "--literal"
      [[ "$RELATIVE"    == true ]] && echo "--relative"
      [[ "$NO_COLOR"    == true ]] && echo "--no-color"
      for e in "${EXTENSIONS[@]}"; do echo "-e $e"; done
      for x in "${EXCLUDES[@]}";   do echo "-$x"; done
    ) 2>/dev/null || true
  done
}

do_results() {
  local match_count=0 file_count=0
  declare -A seen_files
  declare -A seen_content

  while IFS= read -r line; do
    [[ -z "$line" ]] && continue

    if [[ "$line" == "--" ]]; then
      echo -e "  $(c $DIM '--')"; continue
    fi

    local file linenum content sep
    if [[ "$line" =~ ^([^:]+):([0-9]+):(.*)$ ]]; then
      file="${BASH_REMATCH[1]}"; linenum="${BASH_REMATCH[2]}"; content="${BASH_REMATCH[3]}"; sep=":"
    elif [[ "$line" =~ ^([^-]+)-([0-9]+)-(.*)$ ]]; then
      file="${BASH_REMATCH[1]}"; linenum="${BASH_REMATCH[2]}"; content="${BASH_REMATCH[3]}"; sep="-"
    else
      continue
    fi

    file="$(abs_path "$file")"

    if [[ "$sep" == ":" && "$UNIQUE" == true ]]; then
      [[ -n "${seen_content[$content]+_}" ]] && continue
      seen_content[$content]=1
    fi

    if [[ -z "${seen_files[$file]+_}" ]]; then
      seen_files[$file]=1; (( file_count++ )) || true; echo
    fi

    local disp; disp="$(display_path "$file")"
    if [[ "$sep" == ":" ]]; then
      local hl; hl="$(highlight "$content")"
      echo -e "  $(c $GREEN "${disp}:${linenum}:1:")  ${hl}"
    else
      echo -e "  $(c $DIM "${disp}:${linenum}:")  $(c $DIM "$content")"
    fi

    [[ "$sep" == ":" ]] && (( match_count++ )) || true

    if [[ "$MAX_MATCHES" -gt 0 && $match_count -ge $MAX_MATCHES ]]; then
      echo; echo -e "  $(c $YELLOW "-- stopped at $MAX_MATCHES matches --")"; break
    fi

  done < <(collect_results)

  echo
  if [[ $match_count -eq 0 ]]; then
    echo -e "  $(c $DIM 'no matches found')"
  else
    echo -e "  $(c $BOLD "$match_count") $(c $DIM "match$([ $match_count -ne 1 ] && echo 'es') across") $(c $BOLD "$file_count") $(c $DIM "file$([ $file_count -ne 1 ] && echo 's')")"
  fi
  echo
}

# ── dispatch ──────────────────────────────────────────────────────────────────
if [[ "$DO_WATCH" == true ]]; then
  do_watch; exit 0
fi

print_header

if   [[ "$JSON"       == true ]]; then do_json
elif [[ "$DO_REPLACE" == true ]]; then do_replace
elif [[ "$FILES_ONLY" == true ]]; then do_files_only
elif [[ "$COUNT_ONLY" == true ]]; then do_count
elif [[ "$DO_OPEN"    == true ]]; then do_results; do_open
else                                   do_results
fi
