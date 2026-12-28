#!/usr/bin/env bash
# Put each review worktree (paths of .env.review) on the latest commit of its branch to review
# (<REPO>_REVIEW_BRANCH of .env.review, main by default). Creates the worktree from the usual
# checkout (paths of .env) when it does not exist yet.
# Usage: scripts/review-sync.sh [.env] [.env.review]
set -euo pipefail
cd "$(dirname "$0")/.."

ENV_FILE=${1:-.env}
REVIEW_ENV_FILE=${2:-.env.review}
if [[ ! -f "$REVIEW_ENV_FILE" ]]; then
  echo "$REVIEW_ENV_FILE not found: cp .env.review.example .env.review" >&2
  exit 1
fi

# Last value of a KEY=value line, without quotes (same parsing as `make pull-all`)
get() { sed -n "s/^$1=//p" "$2" | tail -n 1 | tr -d "'\"\r"; }

for repo in BACKEND WORKER MOBILE WEB; do
  name=$(echo "$repo" | tr '[:upper:]' '[:lower:]')
  src=$(get "${repo}_PATH_FOLDER" "$ENV_FILE")
  dst=$(get "${repo}_PATH_FOLDER" "$REVIEW_ENV_FILE")
  branch=$(get "${repo}_REVIEW_BRANCH" "$REVIEW_ENV_FILE")
  branch=${branch:-main}

  if [[ -z "$src" || -z "$dst" ]]; then
    echo "$name: ${repo}_PATH_FOLDER missing in $ENV_FILE or $REVIEW_ENV_FILE, skipped"
    continue
  fi
  # Relative paths are resolved from this folder, like docker compose does
  src=$(realpath -m "$src")
  dst=$(realpath -m "$dst")
  if [[ "$src" == "$dst" ]]; then
    echo "$name: uses your usual checkout, not synced"
    continue
  fi

  # Fetch where the checkout happens: the review dir may be a separate clone, not a worktree of $src
  git_dir=$src
  [[ -e "$dst" ]] && git_dir=$dst
  # Offline: keep going with the last fetched commit
  git -C "$git_dir" fetch --quiet origin "$branch" || echo "$name: fetch failed, using the last fetched origin/$branch" >&2
  if ! git -C "$git_dir" rev-parse --verify --quiet "origin/$branch^{commit}" > /dev/null; then
    echo "$name: origin/$branch not found, check ${repo}_REVIEW_BRANCH in $REVIEW_ENV_FILE" >&2
    exit 1
  fi
  if [[ -e "$dst" ]]; then
    # --quiet hides git's "leaving commits behind" warning: local commits, or a PR that was rebased
    old=$(git -C "$dst" rev-parse HEAD)
    if [[ -n "$(git -C "$dst" rev-list -n 1 "$old" --not --remotes)" ]]; then
      echo "$name: previous commit ${old:0:7} is on no remote branch anymore, get it back with: git -C $dst checkout --detach $old" >&2
    fi
    git -C "$dst" checkout --quiet --detach "origin/$branch"
  else
    git -C "$src" worktree add --quiet --detach "$dst" "origin/$branch"
  fi
  echo "$name: $branch @ $(git -C "$dst" log -1 --format='%h %s')"
done
