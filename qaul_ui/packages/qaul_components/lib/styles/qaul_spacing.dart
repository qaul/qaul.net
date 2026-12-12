/// The horizontal page margin.
///
/// The visible edge of every component (text, icon ink, control track,
/// surface border) sits this far from the edge of the area it is laid out in:
/// the window, a split-view pane, the area next to the navigation rail, a
/// centred content column, or the surface of a dialog, sheet or menu.
///
/// Controls whose ink does not fill their layout box (icons, icon buttons,
/// switches, text buttons) keep their full box; the padding before them is
/// reduced by the space between box and ink instead (see [qaulEdgePadding]).
const double kQaulPageMargin = 20;

/// Material icons draw their ink inside a 20 × 20 live area centred in the
/// 24 × 24 em box, so the ink starts this fraction of the icon size in.
const double kQaulIconLiveAreaInset = 2 / 24;

/// Space between a Material icon's box and its ink, for an icon of
/// [iconSize] whose ink starts [fraction] of its size inside the box.
double qaulIconInkInset(
  double iconSize, {
  double fraction = kQaulIconLiveAreaInset,
}) => iconSize * fraction;

/// Space between the edge of a [slotWidth] box and ink [inkWidth] wide
/// centred in it, plus [inkInset] inside that ink box (e.g. an icon centred
/// in a button).
double qaulCentredInkInset({
  required double slotWidth,
  required double inkWidth,
  double inkInset = 0,
}) => (slotWidth - inkWidth) / 2 + inkInset;

/// Padding between the area edge and a component whose ink starts [inkInset]
/// inside its layout box, so that the ink, not the box, is on
/// [kQaulPageMargin].
double qaulEdgePadding(double inkInset) => kQaulPageMargin - inkInset;
