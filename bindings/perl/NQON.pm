# SPDX-License-Identifier: Apache-2.0
package NQON;
use strict;
use warnings;
use JSON::PP qw(encode_json);

sub _bare_stop {
    my ($c, $nxt) = @_;
    my $o = ord($c);
    return 1 if $o <= 0x20 || $o == 0x7f;
    return 1 if $c eq '"' || $c eq '\\' || $c eq ',' || $c eq '=' || $c eq '{' || $c eq '}' || $c eq '[' || $c eq ']';
    return 1 if $c eq '/' && ($nxt eq '/' || $nxt eq '*');
    return 0;
}

sub parse {
    my ($s) = @_;
    my $n = length($s);
    my $i = 0;
    my $depth = 0;

    my $skip = sub {
        while ($i < $n) {
            my $c = substr($s, $i, 1);
            if ($c =~ /^[ \t\n\r\x0b\f]$/) { $i++; next; }
            if ($c eq '/' && $i + 1 < $n) {
                my $nxt = substr($s, $i + 1, 1);
                if ($nxt eq '/') { $i += 2; $i++ while $i < $n && substr($s, $i, 1) ne "\n"; next; }
                if ($nxt eq '*') {
                    $i += 2; my $closed = 0;
                    while ($i + 1 < $n) {
                        if (substr($s, $i, 2) eq '*/') { $i += 2; $closed = 1; last; }
                        $i++;
                    }
                    die "unterminated block comment\n" unless $closed;
                    next;
                }
            }
            last;
        }
    };

    my $p_str = sub {
        $i++;
        my $out = '';
        while ($i < $n) {
            my $c = substr($s, $i++, 1);
            return $out if $c eq '"';
            die "control char\n" if ord($c) < 0x20;
            if ($c eq '\\') {
                die "unterminated escape\n" if $i >= $n;
                my $e = substr($s, $i++, 1);
                if    ($e eq '"' || $e eq '\\' || $e eq '/') { $out .= $e; }
                elsif ($e eq 'b') { $out .= "\b"; }
                elsif ($e eq 'f') { $out .= "\f"; }
                elsif ($e eq 'n') { $out .= "\n"; }
                elsif ($e eq 'r') { $out .= "\r"; }
                elsif ($e eq 't') { $out .= "\t"; }
                elsif ($e eq 'u') { $out .= chr(hex(substr($s, $i, 4))); $i += 4; }
                else { die "invalid escape \\$e\n"; }
            } else { $out .= $c; }
        }
        die "unterminated string\n";
    };

    my $p_key = sub {
        return $p_str->() if substr($s, $i, 1) eq '"';
        my $start = $i;
        die "expected key\n" unless substr($s, $i, 1) =~ /^[A-Za-z_]$/;
        $i++;
        $i++ while $i < $n && substr($s, $i, 1) =~ /^[A-Za-z0-9_-]$/;
        return substr($s, $start, $i - $start);
    };

    my ($p_entries, $p_array, $p_val);

    $p_entries = sub {
        my ($exp) = @_;
        die "max depth\n" if ++$depth > 32;
        my %out;
        while (1) {
            $skip->();
            last if !$exp && $i >= $n;
            if ($exp && $i < $n && substr($s, $i, 1) eq '}') { $i++; last; }
            die "expected '}'\n" if $i >= $n;
            my $k = $p_key->();
            $skip->();
            die "expected '=' or '{'\n" if $i >= $n;
            my $v;
            my $ch = substr($s, $i, 1);
            if ($ch eq '=') { $i++; $v = $p_val->(); }
            elsif ($ch eq '{') { $i++; $v = $p_entries->(1); }
            else { die "expected '=' or '{'\n"; }
            die "duplicate key $k\n" if exists $out{$k};
            $out{$k} = $v;
            my $before = $i;
            $skip->();
            if ($i < $n && substr($s, $i, 1) eq ',') { $i++; next; }
            last if !$exp && $i >= $n;
            if ($exp && $i < $n && substr($s, $i, 1) eq '}') { $i++; last; }
            die "expected separator\n" if $i >= $n || $i == $before;
        }
        $depth--;
        return \%out;
    };

    $p_array = sub {
        die "max depth\n" if ++$depth > 32;
        $i++;
        my @out;
        while (1) {
            $skip->();
            if ($i < $n && substr($s, $i, 1) eq ']') { $i++; last; }
            die "expected ']'\n" if $i >= $n;
            push @out, $p_val->();
            my $before = $i;
            $skip->();
            if ($i < $n && substr($s, $i, 1) eq ',') { $i++; next; }
            if ($i < $n && substr($s, $i, 1) eq ']') { $i++; last; }
            die "expected separator\n" if $i >= $n || $i == $before;
        }
        $depth--;
        return \@out;
    };

    $p_val = sub {
        $skip->();
        die "expected value\n" if $i >= $n;
        my $c = substr($s, $i, 1);
        return $p_str->() if $c eq '"';
        if ($c eq '{') { $i++; return $p_entries->(1); }
        return $p_array->() if $c eq '[';
        my $start = $i;
        while ($i < $n) {
            my $nxt = ($i + 1 < $n) ? substr($s, $i + 1, 1) : '';
            last if _bare_stop(substr($s, $i, 1), $nxt);
            $i++;
        }
        die "expected value\n" if $i == $start;
        my $tok = substr($s, $start, $i - $start);
        return JSON::PP::true  if $tok eq 'true';
        return JSON::PP::false if $tok eq 'false';
        return undef           if $tok eq 'null';
        return 0 + $tok if $tok =~ /^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$/;
        return $tok;
    };

    $skip->();
    my $res = ($i < $n && substr($s, $i, 1) eq '{') ? do { $i++; $p_entries->(1) } : $p_entries->(0);
    $skip->();
    die "trailing input\n" if $i != $n;
    return $res;
}

sub to_json { return encode_json(parse($_[0])); }
1;
