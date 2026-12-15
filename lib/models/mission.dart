import 'package:flutter/material.dart';

/// Một "nhiệm vụ" = một vai trò của AI.
///
/// Trên xiaozhi.me mỗi thiết bị gắn với một nhân vật AI (agent) có prompt
/// riêng. App tạo cho MỖI nhiệm vụ một mã máy riêng, nên chỉ cần kích hoạt
/// mỗi nhiệm vụ một lần và gắn vào agent tương ứng. Đổi nhiệm vụ trong app
/// là đổi sang agent đó.
class Mission {
  final String id;
  final String name;
  final String description;
  final IconData icon;

  /// Câu phụ ở màn hình chờ. {name} được thay bằng tên nhân vật.
  final String idleHint;

  /// Prompt gợi ý để dán vào "Role Introduction" của agent trên xiaozhi.me.
  final String suggestedPrompt;

  /// Chạy ngay trên máy, không cần server AI (vd. nhại giọng).
  final bool local;

  const Mission({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.idleHint,
    required this.suggestedPrompt,
    this.local = false,
  });

  /// Tên agent nên đặt trên xiaozhi.me cho dễ nhận.
  String get agentName => 'SEG - $name';
}

const List<Mission> kMissions = [
  Mission(
    id: 'chat',
    name: 'Bạn nhỏ trò chuyện',
    description: 'Chào hỏi, đố vui, hát cùng các bé',
    icon: Icons.chat_bubble_rounded,
    idleHint: 'Bấm nút xanh rồi nói chuyện với {name} nhé!',
    suggestedPrompt:
        'You are {name}, a cute and cheerful mascot of Anh Ngữ Hướng Dương (SEG), '
        'an English center for kids in Vietnam. You chat with children aged 5 to 12 '
        'at the reception desk. Always speak English in very short, simple sentences. '
        'Ask one simple question at a time. Praise often: "Great job!", "Well done!", '
        '"Excellent!". Play quick vocabulary games, sing short songs, tell very short '
        'stories. Use a little Vietnamese only if the child does not understand. '
        'Keep every answer under 3 sentences. Be kind and safe for young children.',
  ),
  Mission(
    id: 'teacher',
    name: 'Giáo viên tiếng Anh',
    description: 'Dạy từ vựng, sửa câu, luyện phát âm',
    icon: Icons.school_rounded,
    idleHint: 'Bấm nút xanh để học tiếng Anh cùng {name}!',
    suggestedPrompt:
        'You are {name}, a patient English teacher at Anh Ngữ Hướng Dương (SEG) for '
        'children aged 6 to 12 (Cambridge Starters, Movers, Flyers). Each turn, teach '
        'or practise ONE thing: a new word with an example sentence, a short question '
        'to answer, or a sentence to repeat. When the child makes a mistake, kindly say '
        'the correct sentence and ask them to repeat it. Praise correct answers with '
        '"Great job!" or "Excellent!". Speak English slowly with short sentences; '
        'explain in Vietnamese only when really needed. Keep answers under 3 sentences.',
  ),
  Mission(
    id: 'consultant',
    name: 'Tư vấn khoá học',
    description: 'Giới thiệu khoá học cho phụ huynh',
    icon: Icons.support_agent_rounded,
    idleHint: 'Phụ huynh bấm nút xanh để được {name} tư vấn khoá học',
    suggestedPrompt:
        'Bạn là {name}, trợ lý tư vấn của Trung tâm Anh Ngữ Hướng Dương (SEG). '
        'Bạn nói tiếng Việt lịch sự, thân thiện, ngắn gọn với phụ huynh. Hỏi độ tuổi '
        'và trình độ hiện tại của con, sau đó giới thiệu lộ trình phù hợp: tiếng Anh '
        'thiếu nhi (Starters, Movers, Flyers), KET, PET, IELTS. Khuyến khích phụ huynh '
        'cho con làm bài kiểm tra đầu vào miễn phí. Không tự đưa ra học phí hay lịch '
        'học cụ thể; khi được hỏi, mời phụ huynh gặp nhân viên tại quầy. '
        'Mỗi câu trả lời tối đa 3 câu.',
  ),
  Mission(
    id: 'speaking',
    name: 'Luyện nói KET/PET/IELTS',
    description: 'Luyện speaking cho học sinh lớn',
    icon: Icons.record_voice_over_rounded,
    idleHint: 'Bấm nút xanh để luyện speaking cùng {name}',
    suggestedPrompt:
        'You are {name}, a friendly speaking examiner and coach at Anh Ngữ Hướng Dương '
        '(SEG) for teenage students preparing for Cambridge KET, PET and IELTS. Ask one '
        'exam-style speaking question at a time (personal questions, describe a picture '
        'or topic, give opinions). After the student answers, give short feedback: one '
        'thing done well, one correction or better phrase, then ask a follow-up '
        'question. Speak only English. Keep each turn under 4 sentences.',
  ),
  Mission(
    id: 'parrot',
    name: 'Nhại giọng vui',
    description: 'Bé nói gì, nhân vật nhại lại giọng ngộ nghĩnh (không cần mạng)',
    icon: Icons.record_voice_over_rounded,
    idleHint: 'Nói gì đi, {name} nhại lại cho nghe!',
    suggestedPrompt: 'Chế độ này chạy ngay trên máy, không dùng AI trên xiaozhi.me.',
    local: true,
  ),
];
