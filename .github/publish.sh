#!/usr/bin/env bash
# Used by release.yml. SITE = wago | curseforge | wowinterface, TOKEN = its API token.
# "check" only verifies the token, "upload" publishes MailWatch-<version>.zip with notes.md.
set -euo pipefail
mode=$1
[ -n "${TOKEN:-}" ] || { echo "The API token for $SITE is not set"; exit 1; }
version=$(sed -n 's/^## Version: *//p' MailWatch/MailWatch.toc | tr -d '\r')
interface=$(sed -n 's/^## Interface: *//p' MailWatch/MailWatch.toc | tr -d '\r')
game=$((interface / 10000)).$((interface / 100 % 100)).$((interface % 100))
zip="MailWatch-$version.zip"
out=$(mktemp)

# call <accepted HTTP codes> <curl arguments>
call() {
  local want=$1 code; shift
  code=$(curl -sS -w '%{http_code}' -o "$out" "$@")
  echo "$SITE: HTTP $code"
  [[ " $want " == *" $code "* ]] || { head -c 1000 "$out"; echo; exit 1; }
}

case $SITE in
  curseforge)
    call 200 -H "X-Api-Token: $TOKEN" https://wow.curseforge.com/api/game/wow/versions
    # 88568 is CurseForge's version type for WoW Forever
    id=$(jq -r --arg v "$game" '[.[] | select(.gameVersionTypeID == 88568 and .name == $v) | .id][0] // empty' "$out")
    [ -n "$id" ] || { echo "CurseForge does not know Forever $game"; exit 1; }
    echo "Forever $game has id $id"
    [ "$mode" = upload ] || exit 0
    jq -n --arg n "MailWatch $version" --argjson g "$id" --rawfile c notes.md \
      '{displayName: $n, gameVersions: [$g], releaseType: "release", changelog: $c, changelogType: "markdown"}' > meta.json
    call 200 -H "X-Api-Token: $TOKEN" -F 'metadata=<meta.json' -F "file=@$zip" \
      "https://wow.curseforge.com/api/projects/$CF_ID/upload-file" ;;
  wago)
    curl -sS https://addons.wago.io/api/data/game | jq -e --arg v "$game" '.patches.forever | index($v) != null' > /dev/null \
      || { echo "Wago does not know Forever $game"; exit 1; }
    url="https://addons.wago.io/api/projects/$WAGO_ID/version"
    if [ "$mode" = check ]; then
      # No read-only endpoint: an empty request is refused as invalid (422) only when the token is accepted.
      call 422 -X POST -H "Authorization: Bearer $TOKEN" -H 'Accept: application/json' "$url"
      exit 0
    fi
    jq -n --arg n "$version" --arg g "$game" --rawfile c notes.md \
      '{label: $n, supported_forever_patches: [$g], stability: "stable", changelog: $c}' > meta.json
    call '200 201' -H "Authorization: Bearer $TOKEN" -H 'Accept: application/json' \
      -F 'metadata=<meta.json' -F "file=@$zip" "$url" ;;
  wowinterface)
    if [ "$mode" = check ]; then
      call 200 -H "X-Api-Token: $TOKEN" https://api.wowinterface.com/addons/list.json
      echo "MailWatch in the list: $(jq --arg i "$WOWI_ID" '[.. | objects | select((.id? // "" | tostring) == $i)] | length > 0' "$out")"
      exit 0
    fi
    call 202 -H "X-Api-Token: $TOKEN" -F "id=$WOWI_ID" -F "version=$version" -F "compatible=$game" \
      -F 'changelog=<notes.md' -F "updatefile=@$zip" https://api.wowinterface.com/addons/update ;;
esac
echo "$SITE: done"
