/// 8 biểu cảm chuẩn mà mỗi nhân vật có thể có.
/// Tên file ảnh: assets/characters/<id>/<file>.png
enum CapyFace {
  chao('chao'),
  binhThuong('binh_thuong'),
  ngacNhien('ngac_nhien'),
  vui('vui'),
  cuoiLon('cuoi_lon'),
  suyNghi('suy_nghi'),
  loLang('lo_lang'),
  anMung('an_mung');

  final String file;
  const CapyFace(this.file);
}

/// Một "giao diện nhân vật": tên gọi + bộ hình biểu cảm.
class Character {
  final String id;
  final String name;

  /// Các biểu cảm nhân vật này có hình. Thiếu biểu cảm nào thì app
  /// tự dùng hình gần giống nhất (xem [assetFor]).
  final Set<CapyFace> faces;

  const Character({
    required this.id,
    required this.name,
    this.faces = const {...CapyFace.values},
  });

  String assetFor(CapyFace face) {
    final f = faces.contains(face) ? face : _fallback(face);
    return 'assets/characters/$id/${f.file}.png';
  }

  /// Ảnh đại diện trong màn hình chọn nhân vật.
  String get thumbnail => assetFor(CapyFace.chao);

  CapyFace _fallback(CapyFace face) {
    const order = {
      CapyFace.chao: [CapyFace.vui, CapyFace.binhThuong],
      CapyFace.ngacNhien: [CapyFace.binhThuong],
      CapyFace.vui: [CapyFace.cuoiLon, CapyFace.binhThuong],
      CapyFace.cuoiLon: [CapyFace.vui, CapyFace.binhThuong],
      CapyFace.suyNghi: [CapyFace.binhThuong],
      CapyFace.loLang: [CapyFace.binhThuong],
      CapyFace.anMung: [CapyFace.cuoiLon, CapyFace.vui, CapyFace.binhThuong],
      CapyFace.binhThuong: [CapyFace.chao, CapyFace.vui],
    };
    for (final f in order[face] ?? const <CapyFace>[]) {
      if (faces.contains(f)) return f;
    }
    return faces.first;
  }
}

/// Danh sách nhân vật có trong app.
///
/// Thêm nhân vật mới:
///   1. Tạo thư mục assets/characters/<id>/ và bỏ các file PNG vào
///      (tên file theo CapyFace ở trên, thiếu vài hình cũng được).
///   2. Thêm dòng `- assets/characters/<id>/` vào mục assets trong pubspec.yaml.
///   3. Thêm một Character vào danh sách dưới đây.
const List<Character> kCharacters = [
  Character(id: 'capy', name: 'Capy'),
];
