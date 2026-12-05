import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:json_annotation/json_annotation.dart';
import '../core/mixins/json_serializable_mixin.dart';
import 'participant_info.dart';

part 'room.g.dart';

// Helper function to convert Firestore Timestamp to/from JSON.
Timestamp? _timestampFromJson(dynamic json) => json is Timestamp ? json : null;
Timestamp? _timestampToJson(Timestamp? timestamp) => timestamp;

// --- Data Models ---
@JsonSerializable(explicitToJson: true)
class Room with JsonSerializableMixin {
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  Set<String> get timeKeys => {'createdAt', 'updatedAt'};

  final String roomId;

  final String creatorUid;
  final String managerUid;
  final String title;
  final int maxPlayers;
  final String state;
  final String body;
  final String matchMode;
  final String visibility;
  final bool randomizeSeats;

  /// 遊戲種類（`GameType.id`）；不認得的值不會被配對看到，見 docs/specs/room.md。
  @JsonKey(defaultValue: '')
  final String gameType;
  @JsonKey(defaultValue: false)
  final bool quickMatch;
  final List<ParticipantInfo> participants;

  List<String> get seats => participants.map((p) => p.id).toList();

  @JsonKey(fromJson: _timestampFromJson, toJson: _timestampToJson)
  final Timestamp? createdAt;

  @JsonKey(fromJson: _timestampFromJson, toJson: _timestampToJson)
  final Timestamp? updatedAt;

  Room({
    this.roomId = '', // Default value for when creating from json
    required this.creatorUid,
    required this.managerUid,
    required this.title,
    required this.maxPlayers,
    required this.state,
    required this.body,
    required this.matchMode,
    required this.visibility,
    required this.randomizeSeats,
    this.gameType = '',
    this.quickMatch = false,
    this.participants = const [],
    this.createdAt,
    this.updatedAt,
  });

  /// Creates a Room instance from a Firestore document.
  factory Room.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    if (!doc.exists || doc.data() == null) {
      throw Exception('Room document not found or is empty');
    }
    // Use the generated fromJson factory and then set the non-data field.
    return Room.fromJson(doc.data()!).copyWith(roomId: doc.id);
  }

  /// Creates a copy of the room with new values.
  Room copyWith({
    String? roomId,
    String? creatorUid,
    String? managerUid,
    String? title,
    int? maxPlayers,
    String? state,
    String? body,
    String? matchMode,
    String? visibility,
    bool? randomizeSeats,
    String? gameType,
    bool? quickMatch,
    List<ParticipantInfo>? participants,
    Timestamp? createdAt,
    Timestamp? updatedAt,
  }) {
    return Room(
      roomId: roomId ?? this.roomId,
      creatorUid: creatorUid ?? this.creatorUid,
      managerUid: managerUid ?? this.managerUid,
      title: title ?? this.title,
      maxPlayers: maxPlayers ?? this.maxPlayers,
      state: state ?? this.state,
      body: body ?? this.body,
      matchMode: matchMode ?? this.matchMode,
      visibility: visibility ?? this.visibility,
      randomizeSeats: randomizeSeats ?? this.randomizeSeats,
      gameType: gameType ?? this.gameType,
      quickMatch: quickMatch ?? this.quickMatch,
      participants: participants ?? this.participants,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Room.fromJson(Map<String, dynamic> json) => _$RoomFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$RoomToJson(this);
}