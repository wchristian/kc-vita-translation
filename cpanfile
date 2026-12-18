requires 'perl', '5.020';

requires 'Array::Split';
requires 'Capture::Tiny';
requires 'Devel::Confess';
requires 'Digest::SHA1';
requires 'Feature::Compat::Try';
requires 'File::Which';
requires 'Getopt::Long::Descriptive';
requires 'IO::All';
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
