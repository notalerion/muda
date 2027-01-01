# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

# What `muda update` would bring, without building anything
look() {
    local old wanted='' notes
    old=$(current) || { echo '{"installed": false, "new": false}'; return; }
    lock
    fetch
    old=$(commit_of "$old")
    ! newer "$old" "$wanted" || ! only_page "$old" "$wanted" || wanted=$old
    notes=$(git -C "$share/repo" log --no-decorate --no-merges --format=%s -n 60 "$(span "$old" "$wanted")" 2>/dev/null) || notes=''
    jq -cn --arg from "$(version_of "$old")" --arg to "$(version_of "$wanted")" --arg notes "$notes" --arg channel "$channel" --arg signed "$(signed "$wanted")" \
        --argjson at "$(git -C "$share/repo" log -1 --format=%ct "$wanted")" --argjson new "$([[ $old != "$wanted" ]] && newer "$old" "$wanted" && echo true || echo false)" \
        '{installed: true, new: $new, from: $from, to: $to, at: $at, channel: $channel, signed: $signed, notes: ($notes | split("\n") | map(select(. != "")))}'
}

# What Muda is made of now, for the updates page: no network, nothing changes
facts() {
    local release previous='' stale=false
    release=$(current) || { echo '{"release": ""}'; return; }
    [[ $(built_for "$release") == "$(versions)" ]] || stale=true
    previous=$(earlier | while read -r id; do ! is_ok "$releases/$id" || echo "$id"; done)
    jq -cn --arg left "$(left | while read -r id; do version_of "$id"; done)" --arg release "${release##*/}" --arg path "$release" --arg commit "$(commit_of "$release")" --arg version "$(version_of "$(commit_of "$release")")" --arg channel "$(cat "$share/channel" 2>/dev/null)" \
        --arg previous "$previous" --arg libs "$(missing_libs "$release")" --argjson stale "$stale" --argjson safe "$(safe_level "$release")" \
        --arg reason "$(tail -n 1 "$state/safe" 2>/dev/null)" \
        'def list: split("\n") | map(select(. != ""));
        {release: $release, path: $path, commit: $commit, version: $version, channel: $channel, stale: $stale, safe: $safe, reason: $reason, previous: ($previous | list), left: ($left | list), libs: ($libs | list)}'
}

update() { # both install and update
    local old='' was='' built wanted
    ! old=$(current) || was=$(commit_of "$old")
    lock
    fetch
    if [[ $old ]] && ! newer "$was" "$wanted"; then
        say "$channel has $(version_of "$wanted"), which is not newer than what is installed here ($(version_of "$was")). Nothing changed; it goes on when $channel has caught up"
        echo "$channel" >"$share/channel"
        outside
        return
    fi
    must_be_signed "$wanted"
    [[ ! $old ]] || ! only_page "$was" "$wanted" || wanted=$was
    if [[ $alone && $was != "$wanted" ]] && left | grep -xF "$wanted" >/dev/null; then
        say "$(version_of "$wanted") is the one you went back from: it does not come by itself. 'muda update' brings it"
        return
    fi
    [[ ! $old ]] || sweep "$was" "$wanted"
    if [[ $old && $was != "$wanted" ]]; then
        say "changes:"
        git -C "$share/repo" log --oneline --no-decorate -n 20 "$(span "$was" "$wanted")" 2>/dev/null | sed 's/^/  /' || true
    fi
    build "$wanted"
    echo "$channel" >"$share/channel"
    [[ ! $beside ]] || touch "$share/beside"
    if [[ $(realpath "$built") == "$old" ]]; then
        say "nothing new on $channel"
    else
        activate "$built"
        rm -f "$state/left"
        prune
        # Only a new computer is asked the questions of the first start
        [[ $old || -e $state/first-start.json ]] || { mkdir -p "$state"; echo '{"version": 1, "wanted": true}' >"$state/first-start.json"; }
        say "ready: ${built##*/} ($channel). It is used from the next login."
        [[ -e $system/current ]] || say "updates of the system, the store and private networks need one more step, once: muda root-copy"
    fi
    outside
    # Only who has it gets the version of this release
    if [[ -e $share/twindesk/current ]]; then
        MUDA_TWINDESK_BUILD=$share/twindesk nice "$built/modules/twindesk/build" 9>&- >/dev/null ||
            say "TwinDesk was not built again, the one from before stays"
    fi
}

rollback() {
    local now to
    lock
    now=$(current) && to=$(before "$now" true) || die "there is no earlier release"
    activate "$to" "$now"
    say "back to ${to##*/}. It is used from the next login."
    [[ $(built_for "$to") == "$(versions)" ]] || say "it was built for an older system: it is rebuilt at the next login, or now with 'muda rebuild'"
}

rebuild() {
    local now built
    now=$(current) || die "nothing is installed"
    lock
    tip=refs/heads/$(branch_of "$(followed)")
    build "$(commit_of "$now")"
    [[ $(realpath "$built") == "$now" ]] || { activate "$built"; prune; }
    tell 5 "rebuilt for the updated system. Log out and in to use it."
}
