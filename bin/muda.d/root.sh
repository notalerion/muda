# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

renew() { # commit. Its source alone: what root runs is not compiled
    local wanted=$1 old was why
    [[ $EUID == 0 && $share == "$system" ]] || die "renew is for the copy that belongs to root"
    [[ $wanted =~ ^[0-9a-f]{40}$ ]] || die "renew needs a whole commit"
    umask 022
    old=$(current) || die "there is no copy for root"
    was=$(commit_of "$old")
    [[ $was != "$wanted" ]] || return 0
    lock
    if ! published "$wanted"; then
        why="not in the published repository"
        ! git -C "$share/repo" merge-base --is-ancestor "$wanted" refs/heads/main 2>/dev/null ||
            why="only in the channel dev, and the copy for root follows stable. Once, in a terminal: muda root-copy dev"
        rm -rf "$share/repo"
        die "${wanted:0:10} is $why"
    fi
    ! newer "$wanted" "$was" || return 0
    newer "$was" "$wanted" || die "${wanted:0:10} is not newer than ${was:0:10}, which is here"
    must_be_signed "$wanted"
    sweep "$was" "$wanted"
    lay_for_root "$wanted" "$old"
}

lay_for_root() { # commit [the release that is left]
    local wanted=$1 old=${2:-} dir each
    dir=$releases/${wanted:0:10}-root
    if [[ ! -d $dir ]]; then
        lay_out "$share/repo" "$wanted" "$dir.new"
        sync -f "$dir.new"
        mv -T "$dir.new" "$dir"
        sync -f "$releases"
    fi
    ln -sfT "releases/${dir##*/}" "$share/current"
    sync -f "$share"
    # The release of the image stays: the users have links to it
    for each in "$releases"/*-root "$releases"/*-root.new; do
        [[ ! -d $each || $each == "$dir" || $each == "$old" ]] || rm -rf "$each"
    done
}

# The first copy, on a computer where a user installed Muda, or in place of one that cannot renew itself
root_copy() { # stable|dev
    local way=$1 branch home old wanted=''
    [[ $way == stable || $way == dev ]] || die "root-copy is for stable or dev"
    branch=$(branch_of "$way")
    if [[ $EUID != 0 || $share != "$system" ]]; then
        say "this gets the published Muda ($way) from ${homes[0]} and puts it into $system, where only the administrator can change it"
        exec sudo HOME=/root PATH=/usr/bin:/bin MUDA_SHARE="$system" MUDA_SYSTEM="$system" bash "$tree/bin/muda" root-copy "$way"
    fi
    umask 022
    lock
    for home in "${homes[@]}"; do
        from_home "$home" || continue
        wanted=$(git -C "$share/repo" rev-parse -q --verify "refs/heads/$branch") && break
    done
    [[ $wanted ]] || die "the published repository could not be reached, nothing changed"
    [[ $(git -C "$share/repo" cat-file blob "$wanted:modules/updates/system/muda-update" 2>/dev/null) == *helpers-only* ]] ||
        die "the published Muda ($way) is still too old for this, nothing changed; try again after the next release"
    old=$(current) || old=''
    [[ ! $old ]] || must_be_signed "$wanted"
    echo "$way" >"$share/channel"
    if [[ $old ]] && ! newer "$(commit_of "$old")" "$wanted"; then
        say "the copy is there already and is not older than $way"
        return
    fi
    [[ $old ]] || touch "$helpers_only"
    lay_for_root "$wanted" "$old"
    say "done: $(version_of "$wanted")"
}
