# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

take_in() { # repository [option of git...]: all its branches and tags, as ours. What arrives must match its checksums
    git init -q --bare "$share/repo"
    git -C "$share/repo" config fetch.fsckObjects true
    git -C "$share/repo" "${@:2}" -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=30 \
        fetch -q --prune "$1" '+refs/heads/*:refs/heads/*' '+refs/tags/*:refs/tags/*' 9>&-
}

from_home() { GIT_TERMINAL_PROMPT=0 take_in "$1" -c credential.helper=; } # nobody is asked for a password

followed() { cat "$share/channel" 2>/dev/null || echo stable; }
is_beta() { [[ $1 == beta || $1 == dev ]]; }
branch_of() { is_beta "$1" && echo main || echo stable; } # channel

fetch() { # sets `wanted` to the newest commit of the channel
    local branch
    channel=${channel:-$(followed)}
    branch=$(branch_of "$channel")
    from=${from:-$(git --git-dir="$share/repo" remote get-url origin 2>/dev/null || git -C "$tree" remote get-url origin 2>/dev/null || echo "$tree")}
    take_in "$from" || die "cannot fetch from $from"
    wanted=$(git -C "$share/repo" rev-parse -q --verify "refs/heads/$branch") || die "the source has no '$branch' branch (channel $channel)"
    tip=$wanted
    git -C "$share/repo" config remote.origin.url "$from"
}

# Root asks the public repository itself: nothing of a user's folder is believed
published() { # commit
    local home branch branches=(stable)
    ! is_beta "$(followed)" || branches+=(main)
    for home in "${homes[@]}"; do
        from_home "$home" || continue
        for branch in "${branches[@]}"; do
            ! git -C "$share/repo" merge-base --is-ancestor "$1" "refs/heads/$branch" 2>/dev/null || return 0
        done
    done
    return 1
}

# Who may sign releases is said by the release that is installed, never by the new one.
# Without that file there is nothing to compare with: https and git's checksums are all there is
signed() { # commit; prints yes, no or none
    local signers tag
    signers=$(current)/tools/allowed_signers || true
    [[ -r $signers ]] || { echo none; return; }
    tag=$(git -C "$share/repo" describe --exact-match --tags --match "$version_tags" "$1" 2>/dev/null) || tag=''
    if git -C "$share/repo" -c gpg.ssh.allowedSignersFile="$signers" -c gpg.format=ssh verify-commit "$1" 2>/dev/null ||
        { [[ $tag ]] && git -C "$share/repo" -c gpg.ssh.allowedSignersFile="$signers" -c gpg.format=ssh verify-tag "$tag" 2>/dev/null; }; then
        echo yes
    else
        echo no
    fi
}

must_be_signed() { # commit
    [[ $(signed "$1") != no ]] || die "${1:0:10} is not signed by who made the one before it, nothing changed"
}

# The version a commit carries in its file `version`; nothing if there is none or it is not 1.2.3
number_of() { # commit
    local repo found
    for repo in "$share/repo" "$share/current"; do
        found=$(git -C "$repo" cat-file blob "$1:version" 2>/dev/null | head -c 40) || continue
        [[ ! $found =~ ^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}$ ]] || echo "$found"
        return 0
    done
}

# Never down, for older code would meet newer settings. In one history what contains ours is newer, unless its version is lower
# or gone; where neither contains the other, as in a repository made anew, only a higher version is
newer() { # installed commit, wanted commit
    local ours theirs highest
    ours=$(number_of "$1") theirs=$(number_of "$2")
    highest=$(printf '%s\n' "$ours" "$theirs" | sort -V | tail -n 1)
    if git -C "$share/repo" merge-base --is-ancestor "$1" "$2" 2>/dev/null; then
        [[ ! $ours || $highest == "$theirs" ]]
    else
        [[ $ours && $theirs && $ours != "$theirs" && $highest == "$theirs" ]] &&
            ! git -C "$share/repo" merge-base --is-ancestor "$2" "$1" 2>/dev/null
    fi
}

related() { git -C "$share/repo" merge-base "$1" "$2" >/dev/null 2>&1; } # two commits

# The history of before, once another one has taken its place. A release has all it needs in its own folder
sweep() { # installed commit, wanted commit
    ! related "$1" "$2" || return 0
    # git keeps a second list of the branches there, with those that are gone
    git -C "$share/repo" for-each-ref --format='delete %(refname)' refs/remotes | git -C "$share/repo" update-ref --stdin
    git -C "$share/repo" gc -q --prune=now 2>/dev/null 9>&- || true
}

# What git log shall tell of an update: in another history, what came after the version that is here
span() { # installed commit, wanted commit
    local tag
    tag=refs/tags/v$(number_of "$1")
    if related "$1" "$2"; then
        echo "$1..$2"
    elif git -C "$share/repo" merge-base --is-ancestor "$tag" "$2" 2>/dev/null; then
        echo "$tag..$2"
    else
        echo "$2^!"
    fi
}

# The page of the project, which nothing here reads. A diff that fails says no, and then it is an update
only_page() { # installed commit, wanted commit
    git -C "$share/repo" diff-tree -r --quiet "$1" "$2" -- . ':!README.md' ':!pictures' ':!docs' 2>/dev/null
}

version_of() {
    local repo
    for repo in "$share/repo" "$tree"; do ! git -C "$repo" describe --tags --match "$version_tags" "$1" 2>/dev/null || return 0; done
    echo "${1:0:10}"
}

version() {
    local found
    found=$(version_of "$(commit_of "$(current || echo "$tree")")")
    echo "${found#v}"
}
