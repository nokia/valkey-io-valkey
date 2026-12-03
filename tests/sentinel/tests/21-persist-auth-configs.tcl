# With persist-auth-configs if-present, a sentinel config rewrite (FLUSHCONFIG
# here) must not add the sentinel auth lines to the config file, but it must
# still replace the ones already there.

# Rewrite the sentinel_0 config file without its auth lines, add the new
# setting, and restart sentinel 0 so the file takes effect.
proc sentinel_0_restart_with {extra_lines} {
    set conf [file join "sentinel_0" "sentinel.conf"]
    set content [exec cat $conf]
    set content [regsub -all -line {^(sentinel (auth-pass|auth-user|sentinel-user|sentinel-pass) |persist-auth-configs ).*\n} $content {}]
    set content [string trimright $content "\n"]
    append content "\npersist-auth-configs if-present"
    foreach line $extra_lines {
        append content "\n$line"
    }
    append content "\n"

    set fd [open $conf w]
    puts -nonewline $fd $content
    close $fd

    kill_instance sentinel 0
    restart_instance sentinel 0
}

proc sentinel_0_conf {} {
    return [exec cat [file join "sentinel_0" "sentinel.conf"]]
}

test "persist-auth-configs if-present does not add sentinel auth lines missing from the file" {
    # Saved so the last test can put the file back as it was.
    set ::sentinel_0_conf_orig [sentinel_0_conf]

    sentinel_0_restart_with {}

    S 0 SENTINEL SET mymaster auth-pass pass1
    S 0 SENTINEL SET mymaster auth-user user1
    S 0 SENTINEL CONFIG SET sentinel-user suser1
    S 0 SENTINEL CONFIG SET sentinel-pass spass1
    S 0 SENTINEL FLUSHCONFIG

    set content [sentinel_0_conf]
    assert {[string first "sentinel monitor mymaster" $content] >= 0}
    assert {[string first "sentinel auth-pass" $content] < 0}
    assert {[string first "sentinel auth-user" $content] < 0}
    assert {[string first "sentinel sentinel-user" $content] < 0}
    assert {[string first "sentinel sentinel-pass" $content] < 0}
}

test "persist-auth-configs if-present replaces the sentinel auth lines already in the file" {
    sentinel_0_restart_with {
        "sentinel auth-pass mymaster old"
        "sentinel auth-user mymaster olduser"
        "sentinel sentinel-user oldsuser"
        "sentinel sentinel-pass oldspass"
    }

    S 0 SENTINEL SET mymaster auth-pass new
    S 0 SENTINEL SET mymaster auth-user newuser
    S 0 SENTINEL CONFIG SET sentinel-user newsuser
    S 0 SENTINEL CONFIG SET sentinel-pass newspass
    S 0 SENTINEL FLUSHCONFIG

    set content [sentinel_0_conf]
    assert {[string first {sentinel auth-pass mymaster "new"} $content] >= 0}
    assert {[string first {sentinel auth-user mymaster "newuser"} $content] >= 0}
    assert {[string first {sentinel sentinel-user "newsuser"} $content] >= 0}
    assert {[string first {sentinel sentinel-pass "newspass"} $content] >= 0}
    assert {[string first "mymaster old" $content] < 0}
    assert {[string first "olduser" $content] < 0}
    assert {[string first "oldsuser" $content] < 0}
    assert {[string first "oldspass" $content] < 0}
}

test "persist-auth-configs if-present keeps the sentinel auth lines when the values are cleared" {
    sentinel_0_restart_with {
        "sentinel auth-pass mymaster old"
        "sentinel sentinel-pass oldspass"
    }

    S 0 SENTINEL SET mymaster auth-pass ""
    S 0 SENTINEL CONFIG SET sentinel-pass ""
    S 0 SENTINEL FLUSHCONFIG

    set content [sentinel_0_conf]
    assert {[string first {sentinel auth-pass mymaster old} $content] >= 0}
    assert {[string first {sentinel sentinel-pass "oldspass"} $content] >= 0}
}

test "Restore sentinel 0 config after persist-auth-configs tests" {
    set conf [file join "sentinel_0" "sentinel.conf"]
    set fd [open $conf w]
    puts -nonewline $fd $::sentinel_0_conf_orig
    close $fd

    kill_instance sentinel 0
    restart_instance sentinel 0
    assert_match {*} [S 0 SENTINEL GET-PRIMARY-ADDR-BY-NAME mymaster]
}
