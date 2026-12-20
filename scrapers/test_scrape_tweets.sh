#!/bin/bash
set -eu
script="$(cd "$(dirname "$0")" && pwd)/scrape_tweets.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
cat >curl <<'MOCK'
#!/bin/bash
set -eu
read -r header
echo "$*" >> calls
[[ "$header" == "X-API-Key: sample" ]] || exit 22
[[ "$*" == *"https://api.blipbird.com/twitter/user/last_tweets"* ]] || exit 22
if [[ "$*" == *"cursor=a+b&c"* ]]; then
  echo '{"data":{"tweets":[]},"has_next_page":false}'
else
  echo '{"data":{"tweets":[{"id":"1"}]},"has_next_page":true,"next_cursor":"a+b&c"}'
fi
MOCK
chmod +x curl
export PATH="$tmp:$PATH" API_KEY=legacy TWITTER_API_KEY=old TWEET_PROVIDER=blipbird
unset BLIPBIRD_API_KEY TWEET_MAX_PAGES
if bash "$script" test 42 2>/dev/null; then exit 1; fi
[[ ! -e calls ]]
export BLIPBIRD_API_KEY=sample
bash "$script" test 42
[[ -e tweets/test/json/1.json && ! -e tweets/test/json/2.json ]]
bash "$script" test 42 1
jq -e '.has_next_page == false' tweets/test/json/2.json >/dev/null
[[ $(wc -l < calls) == 2 ]]
export TWEET_PROVIDER=twitterapi
if bash "$script" failed 42; then exit 1; fi
[[ ! -e tweets/failed/json/1.json ]]
echo "OK"
