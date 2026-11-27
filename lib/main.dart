import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'feedback_sender.dart';
import 'models.dart';
import 'valo_api_service.dart';
import 'wishlist_manager.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ValoStoreApp());
}

class ValoStoreApp extends StatelessWidget {
  const ValoStoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ValoStore',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F1923),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFF4655),
          secondary: Color(0xFF38E4AE),
          surface: Color(0xFF151E27),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class _TierFilter {
  final String? uuid;
  final String label;
  final String iconUrl;

  const _TierFilter(this.uuid, this.label, this.iconUrl);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _riotAuthUrl =
      'https://auth.riotgames.com/authorize?'
      'redirect_uri=https%3A%2F%2Fplayvalorant.com%2Fopt_in'
      '&client_id=play-valorant-web-prod'
      '&response_type=token%20id_token'
      '&nonce=1'
      '&scope=account%20openid';

  static const _nonWeaponIds = {
    'player_cards',
    'player_titles',
    'sprays',
    'buddies',
  };

  static const _tiers = [
    _TierFilter(null, 'Tümü', ''),
    _TierFilter(
      '12683d76-48d7-84a3-4e09-6985794f0445',
      'Özel Seri',
      'https://media.valorant-api.com/contenttiers/12683d76-48d7-84a3-4e09-6985794f0445/displayicon.png',
    ),
    _TierFilter(
      '0cebb8be-46d7-c12a-d306-e9907bfc5a25',
      'Üstün Seri',
      'https://media.valorant-api.com/contenttiers/0cebb8be-46d7-c12a-d306-e9907bfc5a25/displayicon.png',
    ),
    _TierFilter(
      '60bca009-4182-7998-dee7-b8a2558dc369',
      'İhtişamlı Seri',
      'https://media.valorant-api.com/contenttiers/60bca009-4182-7998-dee7-b8a2558dc369/displayicon.png',
    ),
    _TierFilter(
      '411e4a55-4e59-7757-41f0-86a53f101bb5',
      'Ultra Seri',
      'https://media.valorant-api.com/contenttiers/411e4a55-4e59-7757-41f0-86a53f101bb5/displayicon.png',
    ),
    _TierFilter(
      'e046854e-406c-37f4-6607-19a9ba8426fc',
      'Seçkin Seri',
      'https://media.valorant-api.com/contenttiers/e046854e-406c-37f4-6607-19a9ba8426fc/displayicon.png',
    ),
  ];

  final ValoApiService _apiService = ValoApiService();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final TextEditingController _searchController = TextEditingController();
  late final WebViewController _webController;

  StoreData? _storeData;
  List<WeaponItem>? _allWeaponsCache;
  List<SkinSetItem>? _allSetsCache;
  WeaponItem? _selectedWeapon;
  SkinSetItem? _selectedSet;
  List<KillSoundItem>? _killSounds;
  bool _loadingKillSounds = false;
  String? _playingSoundUrl;
  String? _downloadingSoundUrl;

  bool _tokenCaught = false;
  bool _isLoading = true;
  bool _showWebView = false;
  int _tabIndex = 0;
  int _remainingSeconds = 0;
  int _wishlistCount = 0;
  String _searchQuery = '';
  String? _selectedTierUuid;
  bool _showTierFilter = false;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _loadWishlistCount();
    _initWebView();
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingSoundUrl = null);
    });
  }

  void _initWebView() {
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (_checkUrlForToken(request.url)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (url) {
            _checkUrlForToken(url);
          },
          onPageFinished: (url) {
            if (!_checkUrlForToken(url) &&
                !_tokenCaught &&
                !url.startsWith('https://playvalorant.com/opt_in')) {
              if (mounted) {
                setState(() {
                  _showWebView = true;
                  _isLoading = false;
                });
              }
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(_riotAuthUrl));
  }

  bool _checkUrlForToken(String url) {
    if (!_tokenCaught &&
        url.startsWith('https://playvalorant.com/opt_in') &&
        url.contains('access_token=')) {
      final fixedUrl = url.replaceFirst('#', '?');
      final token = Uri.parse(fixedUrl).queryParameters['access_token'];
      if (token != null && token.isNotEmpty) {
        _tokenCaught = true;
        setState(() {
          _showWebView = false;
          _isLoading = true;
        });
        _loadStore(token);
        return true;
      }
    }
    return false;
  }

  Future<void> _loadStore(String accessToken) async {
    try {
      final data = await _apiService.getFullStore(accessToken);
      if (!mounted) return;
      setState(() {
        _storeData = data;
        _isLoading = false;
        _tabIndex = 0;
      });
      _startCountdown(data.dailyRemainingSeconds);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _tokenCaught = false;
        _showWebView = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Hata: $e')),
      );
      _webController.loadRequest(Uri.parse(_riotAuthUrl));
    }
  }

  Future<void> _loadWishlistCount() async {
    final list = await WishlistManager.getTrackedSkins();
    if (mounted) {
      setState(() => _wishlistCount = list.length);
    }
  }

  Future<void> _stopKillSound() async {
    await _audioPlayer.stop();
    if (mounted) setState(() => _playingSoundUrl = null);
  }

  Future<void> _playKillSound(KillSoundItem sound) async {
    if (_playingSoundUrl == sound.url) {
      await _stopKillSound();
      return;
    }
    try {
      await _audioPlayer.stop();
      setState(() => _playingSoundUrl = sound.url);
      await _audioPlayer.play(UrlSource(sound.url));
    } catch (_) {
      if (mounted) {
        setState(() => _playingSoundUrl = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${sound.label} oynatılamadı.')),
        );
      }
    }
  }

  Future<void> _saveKillSoundMp3(String setName, KillSoundItem sound) async {
    setState(() => _downloadingSoundUrl = sound.url);
    final file = await _apiService.downloadFileToTemp(
      sound.url,
      '${setName}_${sound.label}.mp3',
    );
    if (!mounted) return;
    setState(() => _downloadingSoundUrl = null);
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('MP3 indirilemedi.')),
      );
      return;
    }
    await Share.shareXFiles([XFile(file.path)], text: '$setName - ${sound.label}');
  }

  Future<void> _selectTab(int index) async {
    final data = _storeData;
    if (data == null) return;
    await _stopKillSound();
    setState(() {
      _tabIndex = index;
      _selectedWeapon = null;
      _selectedSet = null;
      _killSounds = null;
      _searchQuery = '';
      _searchController.clear();
      _selectedTierUuid = null;
      _showTierFilter = false;
    });

    if (index == 4) {
      _countdownTimer?.cancel();
      await _ensureWeaponsLoaded();
      return;
    }

    if (index == 5) {
      _countdownTimer?.cancel();
      await _ensureSetsLoaded();
      return;
    }

    final sec = switch (index) {
      0 => data.dailyRemainingSeconds,
      1 => data.bundleRemainingSeconds,
      2 => data.accessoryRemainingSeconds,
      _ => data.nightMarketRemainingSeconds,
    };
    _startCountdown(sec);
  }

  Future<void> _ensureWeaponsLoaded() async {
    if (_allWeaponsCache != null || _storeData == null) return;
    setState(() => _isLoading = true);
    try {
      final weapons = await _apiService.getAllWeapons(_storeData!);
      if (!mounted) return;
      setState(() {
        _allWeaponsCache = weapons;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Envanter hatası: $e')),
      );
    }
  }

  Future<void> _ensureSetsLoaded() async {
    if (_allSetsCache != null || _storeData == null) return;
    setState(() => _isLoading = true);
    try {
      final weapons =
          _allWeaponsCache ?? await _apiService.getAllWeapons(_storeData!);
      final sets = await _apiService.getAllSkinSets(weapons);
      if (!mounted) return;
      setState(() {
        _allWeaponsCache = weapons;
        _allSetsCache = sets;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Setler yüklenemedi: $e')),
      );
    }
  }

  Future<void> _openSetDetail(SkinSetItem skinSet) async {
    await _stopKillSound();
    setState(() {
      _selectedSet = skinSet;
      _killSounds = null;
      _loadingKillSounds = true;
    });
    final sounds = await _apiService.getSetKillSounds(skinSet.englishName);
    if (!mounted || _selectedSet?.themeUuid != skinSet.themeUuid) return;
    setState(() {
      _killSounds = sounds;
      _loadingKillSounds = false;
    });
  }

  void _startCountdown(int seconds) {
    _countdownTimer?.cancel();
    setState(() => _remainingSeconds = seconds);
    if (seconds <= 0) return;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  String _formatTimer(int totalSec) {
    if (totalSec <= 0) return 'Yenileniyor...';
    final days = totalSec ~/ 86400;
    final hours = (totalSec % 86400) ~/ 3600;
    final minutes = (totalSec % 3600) ~/ 60;
    final secs = totalSec % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    if (days > 0) {
      return 'Kalan Süre: $days gün ${two(hours)}:${two(minutes)}:${two(secs)}';
    }
    return 'Kalan Süre: ${two(hours)}:${two(minutes)}:${two(secs)}';
  }

  Future<void> _logout() async {
    _countdownTimer?.cancel();
    await _stopKillSound();
    await WebViewCookieManager().clearCookies();
    setState(() {
      _storeData = null;
      _allWeaponsCache = null;
      _allSetsCache = null;
      _selectedWeapon = null;
      _selectedSet = null;
      _tokenCaught = false;
      _showWebView = true;
      _isLoading = false;
    });
    _webController.loadRequest(Uri.parse(_riotAuthUrl));
  }

  Future<void> _openSkinDetailByUuid(String uuid) async {
    setState(() => _isLoading = true);
    final details = await _apiService.getSkinFullDetails(uuid);
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (details == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Skin detayı bulunamadı.')),
      );
      return;
    }
    await _openSkinDetailDialog(details, allowTracking: true);
  }

  Future<void> _openSkinDetailDialog(
      SkinFullDetails details, {
        bool allowTracking = false,
      }) async {
    await showDialog(
      context: context,
      builder: (_) => SkinDetailDialog(
        details: details,
        allowTracking: allowTracking,
        apiService: _apiService,
        onWishlistChanged: _loadWishlistCount,
      ),
    );
  }

  void _showFeedbackDialog() {
    final controller = TextEditingController();
    var sending = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: const Color(0xFF151E27),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'GERİ BİLDİRİM',
                        style: TextStyle(
                          color: Color(0xFFECE8E1),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: Color(0xFFECE8E1)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  maxLines: 5,
                  maxLength: 1500,
                  decoration: InputDecoration(
                    hintText: 'Mesajını buraya yaz...',
                    filled: true,
                    fillColor: const Color(0xFF1E2936),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF4655),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: sending
                      ? null
                      : () async {
                    final msg = controller.text.trim();
                    if (msg.length < 3) return;
                    setDialogState(() => sending = true);
                    final (ok, info) =
                    await FeedbackSender.sendFeedback(msg);
                    if (!ctx.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(info)),
                    );
                    if (ok) {
                      Navigator.pop(ctx);
                    } else {
                      setDialogState(() => sending = false);
                    }
                  },
                  child: Text(sending ? 'Gönderiliyor...' : 'Gönder'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showWishlistDialog() async {
    var tracked = await WishlistManager.getTrackedSkins();
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: const Color(0xFF151E27),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'İSTEK LİSTESİ',
                        style: TextStyle(
                          color: Color(0xFFECE8E1),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: Color(0xFFECE8E1)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (tracked.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Takip edilen skin yok.',
                      style: TextStyle(color: Color(0xFF8B97A4)),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: tracked.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final item = tracked[i];
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B2733),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              if (item.iconUrl.isNotEmpty)
                                CachedNetworkImage(
                                  imageUrl: item.iconUrl,
                                  width: 72,
                                  height: 36,
                                  fit: BoxFit.contain,
                                ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: const TextStyle(
                                    color: Color(0xFFECE8E1),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.close,
                                  color: Color(0xFFFF4655),
                                  size: 18,
                                ),
                                onPressed: () async {
                                  await WishlistManager.removeSkin(item.name);
                                  tracked =
                                  await WishlistManager.getTrackedSkins();
                                  await _loadWishlistCount();
                                  setDialogState(() {});
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _audioPlayer.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _storeData;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            if (_showWebView || data == null)
              Offstage(
                offstage: !_showWebView,
                child: WebViewWidget(controller: _webController),
              ),
            if (data != null && !_showWebView) _buildMainBody(data),
            if (_isLoading)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF4655)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainBody(StoreData data) {
    const tabLabels = [
      'Günlük',
      'Paket',
      'Aksesuar',
      'Gece P.',
      'Envanter',
      'Setler',
    ];

    return Column(
      children: [
        Container(
          color: const Color(0xFF151E27),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'VALO STORE',
                      style: TextStyle(
                        color: Color(0xFFECE8E1),
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ),
                  _headerButton(
                    onTap: _showFeedbackDialog,
                    child: const Icon(
                      Icons.bug_report_outlined,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _headerButton(
                    onTap: _showWishlistDialog,
                    child: Text(
                      '🔔 $_wishlistCount',
                      style: const TextStyle(
                        color: Color(0xFFECE8E1),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _headerButton(
                    onTap: _logout,
                    bgColor: const Color(0x26FF4655),
                    child: const Text(
                      'Çıkış',
                      style: TextStyle(
                        color: Color(0xFFFF4655),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _walletPill(
                    'https://media.valorant-api.com/currencies/85ad13f7-3d1b-5128-9eb2-7cd8ee0b5741/displayicon.png',
                    '${data.wallet.vp}',
                    const Color(0xFFFF4655),
                  ),
                  const SizedBox(width: 6),
                  _walletPill(
                    'https://media.valorant-api.com/currencies/e59aa87c-4cbf-517a-5983-6e81511be9b7/displayicon.png',
                    '${data.wallet.rp}',
                    const Color(0xFF38E4AE),
                  ),
                  const SizedBox(width: 6),
                  _walletPill(
                    'https://media.valorant-api.com/currencies/85ca954a-41f2-ce94-9b45-8ca3dd39a00d/displayicon.png',
                    '${data.wallet.kc}',
                    const Color(0xFFF5C542),
                  ),
                ],
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFF151E27),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(tabLabels.length, (i) {
                final selected = i == _tabIndex;
                return GestureDetector(
                  onTap: () => _selectTab(i),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFFF4655)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      tabLabels[i],
                      style: TextStyle(
                        color:
                        selected ? Colors.white : const Color(0xFF8B97A4),
                        fontSize: 12,
                        fontWeight:
                        selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        Expanded(child: _buildActiveTabContent(data)),
      ],
    );
  }

  Widget _buildActiveTabContent(StoreData data) {
    if (_tabIndex == 4) {
      if (_selectedWeapon != null) {
        return _buildWeaponSkinsView(_selectedWeapon!);
      }
      return _buildWeaponGrid();
    }

    if (_tabIndex == 5) {
      if (_selectedSet != null) {
        return _buildSetDetailView(_selectedSet!);
      }
      return _buildSetsListView();
    }

    final (list, emptyMsg) = switch (_tabIndex) {
      0 => (data.dailySkins, 'Günlük mağaza bulunamadı.'),
      1 => (data.bundles, 'Aktif vitrin paketi bulunamadı.'),
      2 => (data.accessories, 'Aksesuar mağazası bulunamadı.'),
      _ => (data.nightMarket, 'Gece Pazarı şu an aktif değil.'),
    };

    return Column(
      children: [
        if (list.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0x26FF4655),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _formatTimer(_remainingSeconds),
              style: const TextStyle(
                color: Color(0xFFFF4655),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? Center(
            child: Text(
              emptyMsg,
              style: const TextStyle(color: Color(0xFF8B97A4)),
            ),
          )
              : ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _buildSkinCard(
              list[i],
              onTap: list[i].isSkin
                  ? () => _openSkinDetailByUuid(list[i].uuid)
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWeaponGrid() {
    final weapons = _allWeaponsCache;
    if (weapons == null) return const SizedBox.shrink();

    final grouped = <String, List<WeaponItem>>{};
    for (final w in weapons) {
      grouped.putIfAbsent(w.categoryName, () => []).add(w);
    }

    final slivers = <Widget>[];
    grouped.forEach((category, list) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Text(
              category,
              style: const TextStyle(
                color: Color(0xFFFF4655),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
          ),
        ),
      );
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.38,
            ),
            delegate: SliverChildBuilderDelegate(
                  (_, i) {
                final weapon = list[i];
                final thumb = weapon.equippedIconUrl.isNotEmpty
                    ? weapon.equippedIconUrl
                    : weapon.defaultIconUrl;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedWeapon = weapon;
                      _searchQuery = '';
                      _searchController.clear();
                      _selectedTierUuid = null;
                      _showTierFilter = false;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF18232E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF243444)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: thumb.isNotEmpty
                              ? CachedNetworkImage(
                            imageUrl: thumb,
                            fit: BoxFit.contain,
                          )
                              : const Icon(
                            Icons.badge_outlined,
                            color: Color(0xFF8B97A4),
                            size: 32,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                weapon.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFECE8E1),
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(
                              '${weapon.ownedCount}/${weapon.skins.length}',
                              style: const TextStyle(
                                color: Color(0xFF38E4AE),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
              childCount: list.length,
            ),
          ),
        ),
      );
    });

    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 16)));
    return CustomScrollView(slivers: slivers);
  }

  Widget _buildWeaponSkinsView(WeaponItem weapon) {
    final isWeaponCat = !_nonWeaponIds.contains(weapon.uuid);
    final filtered = weapon.skins.where((entry) {
      final matchesQuery = _searchQuery.isEmpty ||
          entry.skinItem.name.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesTier =
          _selectedTierUuid == null || entry.contentTierUuid == _selectedTierUuid;
      return matchesQuery && matchesTier;
    }).toList();

    final owned = filtered.where((e) => e.isOwned).toList();
    final unowned = filtered.where((e) => !e.isOwned).toList();

    return Column(
      children: [
        _buildSubHeaderBar(
          title: '${weapon.name} (${weapon.skins.length})',
          backLabel: '← Silahlar',
          onBack: () {
            setState(() {
              _selectedWeapon = null;
              _searchQuery = '';
              _searchController.clear();
              _selectedTierUuid = null;
              _showTierFilter = false;
            });
          },
          showSearch: true,
          searchHint: 'Skin ara (örn: Yağmacı, Seri Tetik)...',
          showFilterButton: isWeaponCat,
        ),
        Expanded(
          child: _buildGroupedSkinEntries(
            owned: owned,
            unowned: unowned,
            unownedHeader: 'DİĞERLERİ (${unowned.length})',
          ),
        ),
      ],
    );
  }

  Widget _buildSetsListView() {
    final sets = _allSetsCache;
    if (sets == null) return const SizedBox.shrink();

    final q = _searchQuery.toLowerCase();
    final filtered = sets.where((set) {
      final matchesQuery = q.isEmpty ||
          set.name.toLowerCase().contains(q) ||
          set.englishName.toLowerCase().contains(q);
      final matchesTier =
          _selectedTierUuid == null || set.contentTierUuid == _selectedTierUuid;
      return matchesQuery && matchesTier;
    }).toList();

    return Column(
      children: [
        _buildSubHeaderBar(
          title: 'Skin Setleri (${filtered.length})',
          showSearch: true,
          searchHint: 'Set ara (örn: Işık Muhafızı, Yağmacı)...',
          showFilterButton: true,
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final skinSet = filtered[i];
              final ownedCount = skinSet.skins.where((e) => e.isOwned).length;
              return GestureDetector(
                onTap: () => _openSetDetail(skinSet),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF18232E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF243444)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (skinSet.bannerUrl.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            height: 110,
                            child: CachedNetworkImage(
                              imageUrl: skinSet.bannerUrl,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              skinSet.name,
                              style: const TextStyle(
                                color: Color(0xFFECE8E1),
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F1923),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$ownedCount / ${skinSet.skins.length} Skin',
                              style: TextStyle(
                                color: ownedCount > 0
                                    ? const Color(0xFF38E4AE)
                                    : const Color(0xFF8B97A4),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSetDetailView(SkinSetItem skinSet) {
    final owned = skinSet.skins.where((e) => e.isOwned).toList();
    final unowned = skinSet.skins.where((e) => !e.isOwned).toList();

    return Column(
      children: [
        _buildSubHeaderBar(
          title: '${skinSet.name} (${skinSet.skins.length})',
          backLabel: '← Setler',
          onBack: () async {
            await _stopKillSound();
            if (!mounted) return;
            setState(() {
              _selectedSet = null;
              _killSounds = null;
            });
          },
          showSearch: false,
          showFilterButton: false,
        ),
        if (_loadingKillSounds || (_killSounds != null && _killSounds!.isNotEmpty))
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF151E27),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF243444)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _loadingKillSounds
                      ? 'Kill sesleri aranıyor...'
                      : 'KILL SESLERİ (DİNLE & MP3)',
                  style: const TextStyle(
                    color: Color(0xFFFF4655),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (!_loadingKillSounds && _killSounds != null) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _killSounds!.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final sound = _killSounds![i];
                        final isPlaying = _playingSoundUrl == sound.url;
                        final isDownloading = _downloadingSoundUrl == sound.url;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E2936),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isPlaying
                                  ? const Color(0xFFFF4655)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () => _playKillSound(sound),
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Text(
                                    '${isPlaying ? "⏹" : "▶"} ${sound.label}',
                                    style: const TextStyle(
                                      color: Color(0xFFECE8E1),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: isDownloading
                                    ? null
                                    : () => _saveKillSoundMp3(skinSet.name, sound),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F1923),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isDownloading ? '...' : '⬇ MP3',
                                    style: const TextStyle(
                                      color: Color(0xFF38E4AE),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        Expanded(
          child: _buildGroupedSkinEntries(
            owned: owned,
            unowned: unowned,
            unownedHeader: 'SET İÇERİĞİ (${unowned.length})',
          ),
        ),
      ],
    );
  }

  Widget _buildSubHeaderBar({
    required String title,
    String? backLabel,
    VoidCallback? onBack,
    required bool showSearch,
    String searchHint = '',
    required bool showFilterButton,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (backLabel != null && onBack != null) ...[
                GestureDetector(
                  onTap: onBack,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E2936),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      backLabel,
                      style: const TextStyle(
                        color: Color(0xFFECE8E1),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFECE8E1),
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (showSearch) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: searchHint,
                        hintStyle: const TextStyle(
                          color: Color(0xFF8B97A4),
                          fontSize: 13,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        filled: true,
                        fillColor: const Color(0xFF18232E),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ),
                if (showFilterButton) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () =>
                        setState(() => _showTierFilter = !_showTierFilter),
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _selectedTierUuid != null
                            ? const Color(0xFFFF4655)
                            : const Color(0xFF1E2936),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _showTierFilter ? 'Filtrele ▴' : 'Filtrele ▾',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (_showTierFilter && showFilterButton) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _tiers.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final tier = _tiers[i];
                  final selected = _selectedTierUuid == tier.uuid;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedTierUuid = tier.uuid),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFFF4655)
                            : const Color(0xFF1E2936),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          if (tier.iconUrl.isNotEmpty) ...[
                            CachedNetworkImage(
                              imageUrl: tier.iconUrl,
                              width: 16,
                              height: 16,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            tier.label,
                            style: TextStyle(
                              color: selected
                                  ? Colors.white
                                  : const Color(0xFFECE8E1),
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupedSkinEntries({
    required List<WeaponSkinEntry> owned,
    required List<WeaponSkinEntry> unowned,
    required String unownedHeader,
  }) {
    final children = <Widget>[];
    if (owned.isNotEmpty) {
      children.add(
        _sectionHeader('SAHİP OLDUKLARIN (${owned.length})', const Color(0xFF38E4AE)),
      );
      for (final entry in owned) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildSkinCard(
              entry.skinItem,
              badgeColor: const Color(0xFF38E4AE),
              onTap: entry.skinItem.isSkin
                  ? () => _openSkinDetailDialog(
                entry.fullDetails,
                allowTracking: false,
              )
                  : null,
            ),
          ),
        );
      }
    }

    if (unowned.isNotEmpty) {
      children.add(_sectionHeader(unownedHeader, const Color(0xFF8B97A4)));
      for (final entry in unowned) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildSkinCard(
              entry.skinItem,
              onTap: entry.skinItem.isSkin
                  ? () => _openSkinDetailDialog(
                entry.fullDetails,
                allowTracking: entry.canAppearInStore,
              )
                  : null,
            ),
          ),
        );
      }
    }

    if (children.isEmpty) {
      return const Center(
        child: Text(
          'Sonuç bulunamadı.',
          style: TextStyle(color: Color(0xFF8B97A4)),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
      children: children,
    );
  }

  Widget _sectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _buildSkinCard(
      SkinItem item, {
        VoidCallback? onTap,
        Color badgeColor = const Color(0xFFFF4655),
      }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF18232E),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF243444)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (item.iconUrl.isNotEmpty) ...[
              SizedBox(
                height: 92,
                child: CachedNetworkImage(
                  imageUrl: item.iconUrl,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          color: Color(0xFFECE8E1),
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (item.subText.isNotEmpty)
                        Text(
                          item.subText,
                          style: const TextStyle(
                            color: Color(0xFF8B97A4),
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F1923),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.priceText,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerButton({
    required VoidCallback onTap,
    required Widget child,
    Color bgColor = const Color(0xFF1E2936),
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      ),
    );
  }

  Widget _walletPill(String iconUrl, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0F1923),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CachedNetworkImage(imageUrl: iconUrl, width: 16, height: 16),
            const SizedBox(width: 6),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SkinDetailDialog extends StatefulWidget {
  final SkinFullDetails details;
  final bool allowTracking;
  final ValoApiService apiService;
  final VoidCallback onWishlistChanged;

  const SkinDetailDialog({
    super.key,
    required this.details,
    required this.allowTracking,
    required this.apiService,
    required this.onWishlistChanged,
  });

  @override
  State<SkinDetailDialog> createState() => _SkinDetailDialogState();
}

class _SkinDetailDialogState extends State<SkinDetailDialog> {
  String _activeImageUrl = '';
  String _activeVideoUrl = '';
  String _selectedInfo = '';
  String _activeFileLabel = '';
  int _selectedChromaIdx = 0;
  int _selectedLevelIdx = -1;
  bool _isTracked = false;
  bool _loadingVideo = false;
  bool _downloadingMedia = false;
  VideoPlayerController? _videoController;

  @override
  void initState() {
    super.initState();
    _activeFileLabel = widget.details.name;
    final first = widget.details.chromas.isNotEmpty
        ? widget.details.chromas.first
        : null;
    if (first != null) {
      _activeImageUrl = first.iconUrl;
      _activeVideoUrl = first.videoUrl;
      _selectedInfo = widget.details.levels.isEmpty
          ? first.name
          : '${first.name} • Dahil';
      _activeFileLabel = first.name;
    }
    _checkTracked();
  }

  Future<void> _checkTracked() async {
    final tracked = await WishlistManager.isTracked(widget.details.name);
    if (mounted) setState(() => _isTracked = tracked);
  }

  Future<void> _stopVideo() async {
    final old = _videoController;
    _videoController = null;
    if (old != null) {
      await old.pause();
      await old.dispose();
    }
  }

  Future<void> _selectPreview({
    required String imageUrl,
    required String videoUrl,
    required String info,
    required String fileLabel,
    int chromaIdx = -1,
    int levelIdx = -1,
  }) async {
    await _stopVideo();
    if (!mounted) return;
    setState(() {
      _activeImageUrl = imageUrl;
      _activeVideoUrl = videoUrl;
      _selectedInfo = info;
      _activeFileLabel = fileLabel;
      _selectedChromaIdx = chromaIdx;
      _selectedLevelIdx = levelIdx;
      _loadingVideo = false;
    });
  }

  Future<void> _playVideo() async {
    if (_activeVideoUrl.isEmpty) return;
    setState(() => _loadingVideo = true);
    await _stopVideo();
    try {
      final ctrl = VideoPlayerController.networkUrl(Uri.parse(_activeVideoUrl));
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.play();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _videoController = ctrl;
        _loadingVideo = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingVideo = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Video oynatılamadı.')),
      );
    }
  }

  Future<void> _downloadAndShare(String url, bool isVideo) async {
    if (url.isEmpty) return;
    setState(() => _downloadingMedia = true);
    final ext = isVideo ? 'mp4' : 'png';
    final file = await widget.apiService.downloadFileToTemp(
      url,
      '$_activeFileLabel.$ext',
    );
    if (!mounted) return;
    setState(() => _downloadingMedia = false);
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('İndirme başarısız oldu.')),
      );
      return;
    }
    await Share.shareXFiles([XFile(file.path)], text: _activeFileLabel);
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final firstChroma =
    details.chromas.isNotEmpty ? details.chromas.first : null;

    return Dialog(
      backgroundColor: const Color(0xFF151E27),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      details.name,
                      style: const TextStyle(
                        color: Color(0xFFECE8E1),
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Color(0xFFECE8E1)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                height: 195,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F1923),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _videoController != null &&
                    _videoController!.value.isInitialized
                    ? Center(
                  child: AspectRatio(
                    aspectRatio: _videoController!.value.aspectRatio,
                    child: VideoPlayer(_videoController!),
                  ),
                )
                    : (_activeImageUrl.isNotEmpty
                    ? CachedNetworkImage(
                  imageUrl: _activeImageUrl,
                  fit: BoxFit.contain,
                )
                    : const SizedBox.shrink()),
              ),
              const SizedBox(height: 8),
              Text(
                _selectedInfo,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF8B97A4),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (_activeVideoUrl.isNotEmpty)
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF4655),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _loadingVideo ? null : _playVideo,
                        child: Text(_loadingVideo ? 'Yükleniyor...' : '▶ Oynat'),
                      ),
                    ),
                  if (_activeVideoUrl.isNotEmpty && _activeImageUrl.isNotEmpty)
                    const SizedBox(width: 8),
                  if (_activeImageUrl.isNotEmpty)
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF38E4AE),
                          side: const BorderSide(color: Color(0xFF2B3A4A)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _downloadingMedia
                            ? null
                            : () => _downloadAndShare(_activeImageUrl, false),
                        child: Text(_downloadingMedia ? '...' : '⬇ Görsel'),
                      ),
                    ),
                  if (_activeVideoUrl.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF38E4AE),
                          side: const BorderSide(color: Color(0xFF2B3A4A)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _downloadingMedia
                            ? null
                            : () => _downloadAndShare(_activeVideoUrl, true),
                        child: Text(_downloadingMedia ? '...' : '⬇ Video'),
                      ),
                    ),
                  ],
                ],
              ),
              if (widget.allowTracking && details.levels.isNotEmpty) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _isTracked
                        ? const Color(0xFF38E4AE)
                        : const Color(0xFFECE8E1),
                    side: BorderSide(
                      color: _isTracked
                          ? const Color(0xFF38E4AE)
                          : const Color(0xFF2B3A4A),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    final added = await WishlistManager.toggleSkin(
                      details.name,
                      firstChroma?.iconUrl ?? '',
                    );
                    widget.onWishlistChanged();
                    if (mounted) setState(() => _isTracked = added);
                  },
                  child: Text(
                    _isTracked
                        ? '✅ Takip Ediliyor (Kaldır)'
                        : '🔔 Mağazaya Gelince Bildir',
                  ),
                ),
              ],
              if (details.chromas.length > 1) ...[
                const SizedBox(height: 14),
                const Text(
                  'RENK SEÇENEKLERİ',
                  style: TextStyle(
                    color: Color(0xFFFF4655),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 54,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: details.chromas.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final chroma = details.chromas[i];
                      final selected = _selectedChromaIdx == i;
                      final thumb = chroma.swatchUrl.isNotEmpty
                          ? chroma.swatchUrl
                          : chroma.iconUrl;
                      return GestureDetector(
                        onTap: () => _selectPreview(
                          imageUrl: chroma.iconUrl,
                          videoUrl: chroma.videoUrl,
                          info:
                          '${chroma.name} • ${chroma.rpCost == 0 ? "Dahil" : "${chroma.rpCost} RP"}',
                          fileLabel: '${details.name}_Renk_${i + 1}',
                          chromaIdx: i,
                        ),
                        child: Container(
                          width: 54,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E2936),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFFFF4655)
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: CachedNetworkImage(
                            imageUrl: thumb,
                            fit: BoxFit.cover,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (details.levels.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'SEVİYELER',
                  style: TextStyle(
                    color: Color(0xFFFF4655),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                ...List.generate(details.levels.length, (i) {
                  final level = details.levels[i];
                  final selected = _selectedLevelIdx == i;
                  final rpText =
                  level.rpCost == 0 ? 'Dahil' : '${level.rpCost} RP';
                  return GestureDetector(
                    onTap: () => _selectPreview(
                      imageUrl: firstChroma?.iconUrl ?? level.iconUrl,
                      videoUrl: level.videoUrl,
                      info:
                      'Seviye ${level.levelNumber}: ${level.name} • $rpText',
                      fileLabel: '${details.name}_Seviye_${level.levelNumber}',
                      levelIdx: i,
                    ),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E2936),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFFFF4655)
                              : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Seviye ${level.levelNumber}',
                                  style: const TextStyle(
                                    color: Color(0xFFECE8E1),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  level.name,
                                  style: const TextStyle(
                                    color: Color(0xFF8B97A4),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F1923),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              level.videoUrl.isNotEmpty
                                  ? '$rpText ▶'
                                  : rpText,
                              style: TextStyle(
                                color: level.rpCost == 0
                                    ? const Color(0xFF38E4AE)
                                    : const Color(0xFFFF4655),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}