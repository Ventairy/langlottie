import 'lottie_animated_scalar.dart';
import 'lottie_fill_palette.dart';
import 'lottie_path_keyframe.dart';

part 'lottie_ellipse.dart';
part 'lottie_fill.dart';
part 'lottie_group.dart';
part 'lottie_group_transform.dart';
part 'lottie_path.dart';
part 'lottie_rect.dart';
part 'lottie_shape_enums.dart';
part 'lottie_stroke.dart';
part 'lottie_trim_path.dart';

/// A shape item inside a Lottie shape group.
///
/// Each variant maps to a Lottie shape type (`ty`):
/// - `sh` → [LottiePath]
/// - `rc` → [LottieRect]
/// - `el` → [LottieEllipse]
/// - `fl` and `gf` → [LottieFill]
/// - `st` → [LottieStroke]
/// - `tm` → [LottieTrimPath]
/// - `tr` → [LottieGroupTransform]
/// - `gr` → [LottieGroup]
sealed class LottieShape {
  const LottieShape();
}
