package label;
use strictures 2;
use parent 'Parse::Binary';
use parsehelper qw' string ';

# An NGUI 3 UILabel. From font_style on, the fields are those of NGUI's UILabel source in their
# serialized order. shrink_to_fit, eh3 and multi_line are its obsolete mShrinkToFit,
# mMaxLineWidth, mMaxLineHeight, mLineWidth and mMultiline, which NGUI 3 only reads to upgrade
# labels made with NGUI 2; what a label does with text that is too long is in overflow.
use constant FORMAT => (
    magic             => 'a136',
    width             => 'L',
    height            => 'L',
    eh                => 'a48',
    text              => string(),
    font_size         => 'L',
    font_style        => 'L',
    alignment         => 'L',
    encoding          => 'L',
    max_line_count    => 'L',
    effect_style      => 'L',
    effect_color      => 'a16',
    symbols           => 'L',
    effect_distance   => 'a8',
    overflow          => 'L',
    material          => 'a12',
    apply_gradient    => 'L',
    gradient_top      => 'a16',
    gradient_bottom   => 'a16',
    spacing_x         => 'l',
    spacing_y         => 'l',
    use_float_spacing => 'L',
    float_spacing_x   => 'a4',
    float_spacing_y   => 'a4',
    shrink_to_fit     => 'L',
    eh3               => 'a12',
    multi_line        => 'L',
);
1;
