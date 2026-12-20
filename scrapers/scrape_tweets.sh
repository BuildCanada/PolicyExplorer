#!/bin/bash

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
  echo "Usage: $0 <username> <user_id> [resume_page]"
  exit 1
fi

USERNAME="$1"
USER_ID="$2"
RESUME_PAGE="$3"
# Blipbird bills per post returned. Fetch one page at a time unless explicitly raised.
case "${TWEET_PROVIDER:-twitterapi}" in
  blipbird)
    KEY=${BLIPBIRD_API_KEY:?Set BLIPBIRD_API_KEY}
    BASE_URL="https://api.blipbird.com/twitter/user/last_tweets"
    MAX_PAGES=${TWEET_MAX_PAGES:-1}
    [[ "$MAX_PAGES" =~ ^[1-9][0-9]*$ ]] || exit 1
    ;;
  twitterapi)
    KEY=${API_KEY:-${TWITTER_API_KEY:?Set API_KEY or TWITTER_API_KEY}}
    BASE_URL="https://api.twitterapi.io/twitter/user/last_tweets"
    MAX_PAGES=0
    ;;
  *) echo "Unknown TWEET_PROVIDER" >&2; exit 1 ;;
esac
FETCHED=0
CURSOR=""

# Create user directory with json and markdown subdirectories
mkdir -p "tweets/$USERNAME/json"
mkdir -p "tweets/$USERNAME/markdown"

if [ -n "$RESUME_PAGE" ]; then
  echo "Resuming from page $RESUME_PAGE..."
  CURSOR=$(jq -er 'select(.has_next_page == true) | .next_cursor | strings | select(length > 0)' \
    "tweets/$USERNAME/json/$RESUME_PAGE.json") || exit 1
  PAGE=$((RESUME_PAGE + 1))
else
  PAGE=1
fi

while true; do
  echo "Fetching page $PAGE for user $USERNAME..."
  PARAMS=(--data-urlencode "userId=$USER_ID")
  if [ -n "$CURSOR" ]; then
    PARAMS+=(--data-urlencode "cursor=$CURSOR")
  fi

  RESPONSE=$(printf 'X-API-Key: %s\n' "$KEY" | curl -q --fail --silent --show-error \
    --max-time 60 --get --url "$BASE_URL" --header @- "${PARAMS[@]}") || exit 1

  # Keep HTTP failures and provider error envelopes out of the markdown converter.
  jq -e '.status != "error" and (.data.tweets | type == "array")' <<< "$RESPONSE" >/dev/null || exit 1
  NEXT=$(jq -r '.next_cursor // empty' <<< "$RESPONSE")
  if jq -e '.has_next_page == true' <<< "$RESPONSE" >/dev/null; then
    if [[ -z "$NEXT" || "$NEXT" == "$CURSOR" ]]; then
      echo "Invalid next cursor" >&2
      exit 1
    fi
  else
    NEXT=""
  fi
  printf '%s\n' "$RESPONSE" > "tweets/$USERNAME/json/$PAGE.json" || exit 1
  FETCHED=$((FETCHED + 1))
  if [[ -z "$NEXT" ]]; then
    echo "No more pages. Exiting."
    break
  fi
  if (( MAX_PAGES && FETCHED >= MAX_PAGES )); then
    echo "Page budget reached. Resume using page $PAGE with the same provider."
    break
  fi
  CURSOR="$NEXT"
  PAGE=$((PAGE + 1))
done
