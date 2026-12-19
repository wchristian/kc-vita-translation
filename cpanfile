requires 'perl', '5.020';

requires 'Array::Split';
requires 'Capture::Tiny';
requires 'Devel::Confess';
requires 'Digest::SHA1';
requires 'Feature::Compat::Try';
requires 'File::Which';
requires 'Getopt::Long::Descriptive';
# Takes IO::All from our fork on GitHub, because 0.87, the newest on CPAN, can't create files on
# another drive on Windows. cpanm can't find this version by itself, so install it first:
#   cpanm https://github.com/wchristian/io-all-pm/archive/refs/tags/v0.87001.tar.gz
# Can go back to plain 'IO::All' once a release has the fix from
# https://github.com/ingydotnet/io-all-pm/pull/123.
requires 'IO::All', '0.87001';
requires 'IPC::Run3';
requires 'Imager';
requires 'Imager::Font::FT2';
requires 'JSON::MaybeXS';
requires 'List::Util', '1.29';
requires 'Locale::PO';
requires 'Mu';
requires 'Parse::Binary';
requires 'XML::LibXML';
requires 'experimental';
requires 'strictures', '2';

on test => sub {
    requires 'Path::Tiny';
    requires 'Test2::V0';
};
