#!/usr/bin/perl
# SPDX-License-Identifier: GPL-2.0-only
# Loads np_helper.dylib inside /usr/bin/perl: MediaRemote only returns Now
# Playing info to platform-signed processes (com.apple.perl). Mode/args come
# from NP_* env vars set by poll.py.
use strict;
use warnings;
use DynaLoader;

my $library = DynaLoader::dl_load_file($ARGV[0], 0) or exit 2;
my $symbol = DynaLoader::dl_find_symbol($library, "np_main") or exit 3;
my $run = DynaLoader::dl_install_xsub("OmniWM::LocalMedia::run", $symbol);
&$run();
