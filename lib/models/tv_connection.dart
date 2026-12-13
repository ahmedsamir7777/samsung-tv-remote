/// Persisted connection settings for a Samsung TV.
class TvConnection {
  final String ip;
  final String? token;

  const TvConnection({required this.ip, this.token});

  TvConnection copyWith({String? ip, String? token}) {
    return TvConnection(ip: ip ?? this.ip, token: token ?? this.token);
  }

  @override
  String toString() => 'TvConnection(ip: $ip, token: $token)';
}
