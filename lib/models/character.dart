/// Các biểu cảm mà một nhân vật có thể có.
/// Tên file ảnh: assets/characters/<id>/<file>.<ext>
enum CapyFace {
  chao('chao'),
  binhThuong('binh_thuong'),
  ngacNhien('ngac_nhien'),
  vui('vui'),
  cuoiLon('cuoi_lon'),
  suyNghi('suy_nghi'),
  loLang('lo_lang'),
  anMung('an_mung'),
  buon('buon'),
  ngu('ngu'),

  /// Cặp hình nhép miệng: cùng tư thế, chỉ khác cái miệng.
  /// Khi Capy đang nói, app đổi qua lại theo âm lượng giọng.
  noiKhep('noi_khep'),
  noiMo('noi_mo');

  final String file;
  const CapyFace(this.file);
}

const _basicFaces = {
  CapyFace.chao,
  CapyFace.binhThuong,
  CapyFace.ngacNhien,
  CapyFace.vui,
  CapyFace.cuoiLon,
  CapyFace.suyNghi,
  CapyFace.loLang,
  CapyFace.anMung,
};

/// Một "giao diện nhân vật": tên gọi + bộ hình biểu cảm.
class Character {
  final String id;
  final String name;

  /// Đuôi file ảnh: png hoặc webp.
  final String ext;

  /// Các biểu cảm nhân vật này có hình. Thiếu biểu cảm nào thì app
  /// tự dùng hình gần giống nhất (xem [assetFor]).
  final Set<CapyFace> faces;

  const Character({
    required this.id,
    required this.name,
    this.ext = 'png',
    this.faces = _basicFaces,
  });

  /// Có đủ cặp hình để nhép miệng không.
  bool get canLipSync =>
      faces.contains(CapyFace.noiKhep) && faces.contains(CapyFace.noiMo);

  String assetFor(CapyFace face) {
    final f = faces.contains(face) ? face : _fallback(face);
    return 'assets/characters/$id/${f.file}.$ext';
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
      CapyFace.loLang: [CapyFace.buon, CapyFace.binhThuong],
      CapyFace.anMung: [CapyFace.cuoiLon, CapyFace.vui, CapyFace.binhThuong],
      CapyFace.binhThuong: [CapyFace.chao, CapyFace.vui],
      CapyFace.buon: [CapyFace.loLang, CapyFace.binhThuong],
      CapyFace.ngu: [CapyFace.vui, CapyFace.binhThuong],
      CapyFace.noiKhep: [CapyFace.binhThuong, CapyFace.vui],
      CapyFace.noiMo: [CapyFace.cuoiLon, CapyFace.vui, CapyFace.binhThuong],
    };
    for (final f in order[face] ?? const <CapyFace>[]) {
      if (faces.contains(f)) return f;
    }
    return faces.first;
  }
}

/// Danh sách nhân vật có trong app. Nhân vật đầu tiên là mặc định.
///
/// Thêm nhân vật mới:
///   1. Tạo thư mục assets/characters/<id>/ và bỏ các file ảnh vào
///      (tên file theo CapyFace ở trên, thiếu vài hình cũng được).
///   2. Thêm dòng `- assets/characters/<id>/` vào mục assets trong pubspec.yaml.
///   3. Thêm một Character vào danh sách dưới đây.
const List<Character> kCharacters = [
  Character(
    id: 'capy3d',
    name: 'Capy',
    ext: 'webp',
    faces: {...CapyFace.values},
  ),
  Character(
    id: 'sunflower',
    name: 'Sunflower',
    ext: 'webp',
    faces: {...CapyFace.values},
  ),
  Character(id: 'capy', name: 'Capy trà sữa'),
];
