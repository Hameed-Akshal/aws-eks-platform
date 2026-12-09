#!/usr/bin/env bash
set -euo pipefail

: "${REPO:?missing repository}" "${TARGET_ENV:?missing environment}" "${SCOPE:?missing scope}" "${PROMOTION_PR:?missing promotion PR}" "${RUN_SHA:?missing commit}"
case "$TARGET_ENV" in stage|prod) ;; *) exit 1 ;; esac
case "$SCOPE" in infra|app) ;; *) exit 1 ;; esac
[[ "$PROMOTION_PR" =~ ^[1-9][0-9]*$ ]]
marker=".github/promotions/$SCOPE-$TARGET_ENV.txt"

pr="$(gh api "repos/$REPO/pulls/$PROMOTION_PR")"
head="$(jq -er --arg sha "$RUN_SHA" '
  select(.merged == true and .base.ref == "main" and .merge_commit_sha == $sha)
  | .head.sha
' <<< "$pr")" || { echo "Run must target the exact main commit from the merged promotion PR." >&2; exit 1; }

gh api --paginate --slurp "repos/$REPO/pulls/$PROMOTION_PR/files" |
  jq -e --arg marker "$marker" 'flatten | any(.filename == $marker and (.status == "added" or .status == "modified"))' >/dev/null ||
  { echo "Promotion PR must update $marker." >&2; exit 1; }

gh api --paginate --slurp "repos/$REPO/pulls/$PROMOTION_PR/reviews" |
  jq -e --arg head "$head" '
    flatten
    | map(select((.user.login | ascii_downcase) == "hameed-akshal"
      and (.state == "APPROVED" or .state == "CHANGES_REQUESTED" or .state == "DISMISSED")))
    | sort_by(.id) | last | .state == "APPROVED" and .commit_id == $head
  ' >/dev/null ||
  { echo "Hameed-Akshal must approve the final PR revision." >&2; exit 1; }

[[ -f "$marker" && ! -L "$marker" ]]
if [[ "$SCOPE" == "app" ]]; then
  approved_tag="$(cat "$marker")"
  [[ "$approved_tag" =~ ^[0-9a-f]{40}$ && "$approved_tag" == "${IMAGE_TAG:-}" ]] ||
    { echo "image_tag must match the release SHA in $marker." >&2; exit 1; }
fi
