#!/bin/bash
# Makes Yaap's public repository (PLAN.md, Going public): the private repo's
# main, squashed into one commit by the maintainer, in a new folder. It checks
# the tree holds nothing personal or secret, then runs every test in the copy,
# as a fresh clone would. It publishes nothing: it ends with the commands that
# do.
#
#   scripts/go-public.sh [--out DIR] [--domain DOMAIN] [--email EMAIL]
#
#   --out DIR        where to make it (default: yaap-public next to this repo)
#   --domain DOMAIN  the site's domain, for the public repository's homepage
#   --name, --email  who the commit is by (default: this repo's git user)
#   --ref REF        what to squash (default: origin/main, fetched first)
#   --no-tests       skip the tests (scripts/test/go-public.test.sh uses it)
#   --repo DIR       the repository to read (default: this one)
#
# Runs on the stock macOS /bin/bash 3.2.
set -eu

public="cesarvenzac/yaap"
archive="yaap-archive"

repo="$(cd "$(dirname "$0")/.." && pwd)"
ref="origin/main"
out=""
domain=""
name=""
email=""
tests=1

usage() { sed -n '8,15p' "$0" | sed -E 's/^# ?//'; }
die() { echo "go-public: $*" >&2; exit 2; }
value() { [ $# -ge 2 ] && [ -n "$2" ] || die "$1 needs a value"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --out) value "$@"; out="$2"; shift 2 ;;
    --domain) value "$@"; domain="$2"; shift 2 ;;
    --name) value "$@"; name="$2"; shift 2 ;;
    --email) value "$@"; email="$2"; shift 2 ;;
    --ref) value "$@"; ref="$2"; shift 2 ;;
    --repo) value "$@"; repo="$(cd "$2" && pwd)"; shift 2 ;;
    --no-tests) tests=0; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; die "unknown option $1" ;;
  esac
done

[ -n "$out" ] || out="$(dirname "$repo")/yaap-public"
[ -n "$name" ] || name="$(git -C "$repo" config user.name || true)"
[ -n "$email" ] || email="$(git -C "$repo" config user.email || true)"
[ -n "$name" ] && [ -n "$email" ] || die "no git user: pass --name and --email"
if [ -e "$out" ] && [ -n "$(ls -A "$out" 2> /dev/null)" ]; then
  die "$out already exists: remove it, or pass another --out"
fi

if [ "$ref" = "origin/main" ]; then
  git -C "$repo" fetch -q origin main
fi
sha="$(git -C "$repo" rev-parse --verify -q "$ref^{commit}")" || die "no commit at $ref"
short="$(git -C "$repo" rev-parse --short "$sha")"

# Only what's committed goes: git archive leaves out untracked files (.claude/,
# build folders, dist/) and changes not yet committed.
echo "==> Exporting $ref ($short) to $out"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
git -C "$repo" archive --format=tar "$sha" | tar -x -C "$out"
cd "$out"

# ------------------------------------------------------------ the checks
echo "==> Checking it holds nothing personal or secret"
problems=0
# Each problem is printed as file:line only, never the matching text, so a
# secret doesn't end up in a terminal's scrollback.
report() {
  if [ -n "$2" ]; then
    where="$(printf '%s\n' "$2" | cut -d: -f1,2 | sed -E 's#^\./##' | sort -u)"
    echo "  ✗ $1:"
    printf '%s\n' "$where" | sed 's/^/      /'
    problems=$((problems + $(printf '%s\n' "$where" | wc -l)))
  fi
}
# -a reads binaries too: an image's metadata can carry its maker's home path.
search() { LC_ALL=C grep -rnaoE -e "$1" . 2> /dev/null || true; }

# Home folders: only the placeholders (/Users/you, /home/me) belong here.
report "a home folder that isn't a placeholder (use /Users/you)" \
  "$(search '/(Users|home)/[A-Za-z0-9._-]+' | grep -vE ':/(Users|home)/(you|me|meow|runner|Shared)$' || true)"

# Session and tool IDs: fixtures use the placeholder IDs (CLAUDE.md).
report "an ID that isn't a placeholder (use 11111111-2222-4333-8444-555555555555)" \
  "$(search '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' \
    | grep -viE ':(11111111-2222-4333-8444-555555555555|66666666-7777-4888-9999-000000000000|00000000-0000-0000-0000-000000000000)$' || true)"

report "an email address" \
  "$(search '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' \
    | grep -viE '[:@]([a-z0-9-]+\.)?noreply\.github\.com$|@example\.(com|org|net)$|@[0-9]+x\.(png|jpg|jpeg|pdf)$' || true)"

report "what looks like a key or a token" \
  "$(search '-----BEGIN [A-Z ]*PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}|sk-ant-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}')"

report "a file that shouldn't be public" \
  "$(find . \( -name '*.p8' -o -name '*.p12' -o -name '*.pem' -o -name '*.key' -o -name '*.cer' \
    -o -name '*.mobileprovision' -o -name '.env' -o -name '.env.*' -o -name '*.dmg' -o -name '.DS_Store' \
    -o -name '*.xcuserstate' -o -path './.claude' \) -print)"

report "a file over 5 MB" "$(find . -type f -size +5M)"

# The product name is Yaap (CLAUDE.md, Rules).
report "Claude in a bundle ID or app name" \
  "$(grep -nHiE '(PRODUCT_BUNDLE_IDENTIFIER|bundleIdPrefix|CFBundle(Display)?Name):.*claude' macos/project.yml 2> /dev/null || true)"

if [ "$problems" -gt 0 ]; then
  cd /
  rm -rf "$out"
  echo "go-public: $problems problems, so nothing was made ($out is removed)." >&2
  echo "Fix them on main, then run this again." >&2
  exit 1
fi
echo "  ✓ no home folders, IDs, emails, keys or stray files"

# What's still to do before the launch: worth knowing, not a reason to stop.
warnings=""
warn() { warnings="$warnings  • $*
"; }
if grep -qE '^ *(download|github|security): "",' site/assets/js/common.js 2> /dev/null; then
  warn "the site's LINKS aren't all set (site/assets/js/common.js)"
fi
if grep -q '^const PUBLIC = false;' site/assets/js/common.js 2> /dev/null; then
  warn "the site still says Download is coming: set PUBLIC to true in site/assets/js/common.js once 0.9.0 is released"
fi
if grep -qE '^ *tip: "",' site/assets/js/common.js 2> /dev/null; then
  warn "no tip page yet (LINKS.tip in site/assets/js/common.js, and the README)"
fi
if grep -q 'X-Robots-Tag: noindex' site/_headers 2> /dev/null; then
  warn "the site still asks search engines to skip it: take X-Robots-Tag out of site/_headers and deploy"
fi
if grep -q 'property="og:image" content="assets/' site/index.html 2> /dev/null; then
  warn "og:image isn't an absolute URL yet, so link previews show no picture (site/README.md)"
fi

# ------------------------------------------------------------ the commit
echo "==> Making the one commit, by $name <$email>"
git init -q -b main
# -f: everything exported goes in, even a tracked file a .gitignore rule matches.
git add -A -f
GIT_AUTHOR_NAME="$name" GIT_AUTHOR_EMAIL="$email" GIT_COMMITTER_NAME="$name" GIT_COMMITTER_EMAIL="$email" \
  git -c core.hooksPath=/dev/null -c commit.gpgsign=false commit -q \
  -m "Yaap 0.9, the public beta" \
  -m "Yaap approves Claude Code's permission requests and answers its questions from a small floating panel. This is its first public commit, squashed from the private repository's main ($short)."

# ------------------------------------------------------------ the tests
if [ "$tests" -eq 1 ]; then
  echo "==> Running every test in the copy, as a fresh clone would"
  PATH="$HOME/.cargo/bin:$PATH"
  logs="$(mktemp -d)"
  failed=0
  run() {
    label="$1"
    shift
    printf '  %-10s ' "$label"
    if "$@" > "$logs/$label.log" 2>&1; then
      echo "ok"
    else
      echo "FAILED (log: $logs/$label.log)"
      tail -15 "$logs/$label.log" | sed 's/^/      /'
      failed=$((failed + 1))
    fi
  }
  run bridge bash -c 'cd bridge && cargo test --locked && cargo clippy --locked --all-targets -- -D warnings'
  run plugin bash plugin/test/yaap-hook.test.sh
  run spike bash -c 'node spike/test/popup.test.js && bash spike/test/hook.test.sh'
  run kit bash scripts/test/go-public.test.sh
  run site python3 site/check.py
  run deploy bash -c 'npm ci && npm run site:check'
  if command -v claude > /dev/null; then
    run plugins bash -c 'claude plugin validate plugin && claude plugin validate .'
  fi
  run yaapcore bash -c 'cd macos/YaapCore && swift test'
  # The app, built from nothing: Sparkle comes from its package, as for anyone.
  run app bash -c 'cd macos && xcodegen generate && xcodebuild -project Yaap.xcodeproj -scheme Yaap -derivedDataPath build.noindex/DerivedData test'
  if [ -n "$(git status --porcelain)" ]; then
    echo "  ✗ the tests changed or left files git would see:"
    git status --porcelain | sed 's/^/      /'
    failed=$((failed + 1))
  fi
  if [ "$failed" -gt 0 ]; then
    echo "go-public: $failed failed. Nothing is published; fix them on main, remove $out and run this again." >&2
    exit 1
  fi
  rm -rf "$logs"
fi

files="$(git ls-files | wc -l | tr -d ' ')"
echo
echo "==> Ready: $out"
echo "  One commit ($(git rev-parse --short HEAD)), $files files, by $name <$email>."
echo "  Squashed from $ref ($short)."
if [ -n "$warnings" ]; then
  echo
  echo "Before the launch:"
  printf '%s' "$warnings"
fi
homepage=""
if [ -n "$domain" ]; then homepage=" --homepage https://$domain"; fi
cat << EOF

Nothing is published. To go public, in this order (PLAN.md, Going public):

  1. Rename the private repository, so the public one can take its name:
       gh repo rename $archive --repo $public --yes
       git -C "$repo" remote set-url origin https://github.com/${public%%/*}/$archive.git
  2. Make the public repository from this folder:
       cd "$out"
       gh repo create $public --public --source . --remote origin --push --description "Approve Claude Code's requests and answer its questions from a small floating panel."$homepage
  3. Turn on private vulnerability reporting (SECURITY.md links to it):
       gh api -X PUT repos/$public/private-vulnerability-reporting
  4. Let the public repository deploy the site to Cloudflare on every push to main
     (site/README.md, Publishing). Each command asks you to paste the value:
       gh secret set CLOUDFLARE_API_TOKEN --repo $public
       gh secret set CLOUDFLARE_ACCOUNT_ID --repo $public
       gh workflow run site.yml --repo $public
EOF
cat << EOF
  5. Publish 0.9 there: macos/RELEASING.md, Each release, step 6, with --repo $public.
  6. Keep working in the same place: swap the folders, so this path is the public
     repository's checkout and the private one sits beside it.
       mv "$repo" "$repo-archive" && mv "$out" "$repo"
EOF
