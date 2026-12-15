import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_message.dart';
import '../models/guardrails.dart';
import '../models/investment_entry.dart';
import '../models/lens.dart';
import '../models/token_item.dart';
import '../services/api_service.dart';
import '../widgets/notepad_dialog.dart';
import '../widgets/system_message_card.dart';

class AppState extends ChangeNotifier {
  static const _kSplashDismissed = 'splash_dismissed';
  static const _kSelectedLenses = 'selected_lenses';
  static const _kOnboardingDone = 'onboarding_done';
  static const _kWatchlistMints = 'watchlist_mints';
  static const _kThemeMode = 'theme_mode';
  static const _kGuardrails = 'guardrails_config';
  static const _kWalletAddress = 'connected_wallet_address';
  static const _kWalletAuthToken = 'connected_wallet_auth_token';
  static const _kWalletLabel = 'connected_wallet_label';
  static const _kSeenMessageIds = 'seen_message_ids';
  static const _kDismissedMessageIds = 'dismissed_message_ids';
  static const _kInvestments = 'investment_history';
  static const _kWalletSnapshots = 'wallet_snapshots_v1';
  static const _kProPassExpiresAt = 'pro_pass_expires_at';
  static const _kProPassTxSig = 'pro_pass_tx_sig';

  /// Compile-time build target passed via `--dart-define=STORE_TARGET=solana|play`.
  static const String storeTarget = String.fromEnvironment(
    'STORE_TARGET',
    defaultValue: 'solana',
  );

  /// Compile-time Firebase Functions URL passed via `--dart-define=API_BASE_URL=...`.
  /// Defaults to the deployed CoinFive Firebase Functions endpoint.
  static const String _defaultApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://us-central1-coin-five-prod.cloudfunctions.net',
  );

  String apiBaseUrl = _defaultApiBaseUrl;

  bool _initialized = false;
  bool _splashDismissed = false;
  bool _onboardingDone = false;
  ThemeMode _themeMode = ThemeMode.dark;
  List<String> _selectedLensIds = [];
  int _activeLensIndex = 0;

  final List<TokenItem> _watchlist = [];
  final Map<String, FeedResult> _feedCache = {};
  bool _loadingFeed = false;
  GuardrailsConfig _guardrails = const GuardrailsConfig();
  String? _walletAddress;
  String? _walletAuthToken;
  String? _walletLabel;
  final List<AppMessage> _messages = [];
  final Set<String> _seenMessageIds = {};
  final Set<String> _dismissedMessageIds = {};
  bool _messagesLoaded = false;
  final List<InvestmentEntry> _investments = [];
  final Map<String, WalletSnapshot> _walletSnapshots = {};
  bool _refreshingInvestments = false;
  bool _syncingWalletTrades = false;
  bool _pendingSwapReturn = false;
  DateTime? _proPassExpiresAt;
  String? _proPassTxSignature;

  bool get initialized => _initialized;
  bool get splashDismissed => _splashDismissed;
  bool get onboardingDone => _onboardingDone;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode != ThemeMode.light;
  List<String> get selectedLensIds => List.unmodifiable(_selectedLensIds);
  int get activeLensIndex => _activeLensIndex;
  List<TokenItem> get watchlist => List.unmodifiable(_watchlist);
  bool get loadingFeed => _loadingFeed;
  GuardrailsConfig get guardrails => _guardrails;
  String? get walletAddress => _walletAddress;
  String? get walletAuthToken => _walletAuthToken;
  String? get walletLabel => _walletLabel;
  bool get isWalletConnected =>
      _walletAddress != null && _walletAddress!.isNotEmpty;

  /// Active messages within their scheduled Firestore time window,
  /// excluding any notes explicitly dismissed by the user.
  List<AppMessage> get activeMessages {
    final now = DateTime.now();
    return _messages
        .where((m) => m.isActiveAt(now) && !_dismissedMessageIds.contains(m.id))
        .toList();
  }

  bool get messagesLoaded => _messagesLoaded;

  /// Next unseen time-delimited manual Notepad message to show once on startup.
  AppMessage? get pendingStartupNote {
    if (!_messagesLoaded) return null;
    for (final msg in activeMessages) {
      if (msg.kind == AppMessageKind.notepad &&
          msg.showOnceOnStartup &&
          !_seenMessageIds.contains(msg.id)) {
        return msg;
      }
    }
    return null;
  }

  /// Latest active manual Notepad message (even if already seen, for replay).
  AppMessage? get latestNotepadMessage {
    for (final msg in activeMessages) {
      if (msg.kind == AppMessageKind.notepad) return msg;
    }
    return null;
  }

  bool isMessageSeen(String id) => _seenMessageIds.contains(id);

  int get unreadMessageCount =>
      activeMessages.where((m) => !_seenMessageIds.contains(m.id)).length;

  List<InvestmentEntry> get investments => List.unmodifiable(_investments);
  List<InvestmentEntry> get lastFiveInvestments =>
      List.unmodifiable(_investments.take(5));
  bool get refreshingInvestments => _refreshingInvestments;
  bool get syncingWalletTrades => _syncingWalletTrades;
  bool get pendingSwapReturn => _pendingSwapReturn;
  WalletSnapshot? get activeWalletSnapshot =>
      _walletAddress == null ? null : _walletSnapshots[_walletAddress!];

  double get totalInvestedUsd =>
      _investments.fold<double>(0, (sum, e) => sum + e.amountUsd);
  double get totalCurrentValueUsd =>
      _investments.fold<double>(0, (sum, e) => sum + e.currentValueUsd);
  double get totalPnlUsd => totalCurrentValueUsd - totalInvestedUsd;
  double get totalPnlPct =>
      totalInvestedUsd > 0 ? (totalPnlUsd / totalInvestedUsd) * 100 : 0;

  DateTime? get proPassExpiresAt => _proPassExpiresAt;
  String? get proPassTxSignature => _proPassTxSignature;
  bool get hasActiveProPass =>
      _proPassExpiresAt != null && _proPassExpiresAt!.isAfter(DateTime.now());

  String? get shortWalletAddress {
    final addr = _walletAddress;
    if (addr == null || addr.length < 10) return addr;
    return '${addr.substring(0, 4)}…${addr.substring(addr.length - 4)}';
  }

  List<LensOption> get activeLenses {
    final list = _selectedLensIds
        .map(findLensById)
        .whereType<LensOption>()
        .toList();
    if (list.isEmpty) {
      return kDefaultLensIds
          .map(findLensById)
          .whereType<LensOption>()
          .toList();
    }
    return list;
  }

  LensOption get currentLens {
    final lenses = activeLenses;
    final idx = _activeLensIndex.clamp(0, lenses.length - 1);
    return lenses[idx];
  }

  FeedResult? feedFor(String lensId) => _feedCache[lensId];

  ApiService get api => ApiService(baseUrl: apiBaseUrl);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _splashDismissed = prefs.getBool(_kSplashDismissed) ?? false;
    _onboardingDone = prefs.getBool(_kOnboardingDone) ?? false;
    _selectedLensIds = prefs.getStringList(_kSelectedLenses) ?? [];
    final savedTheme = prefs.getString(_kThemeMode);
    if (savedTheme == 'light') {
      _themeMode = ThemeMode.light;
    } else {
      _themeMode = ThemeMode.dark;
    }

    final savedGuardrails = prefs.getString(_kGuardrails);
    if (savedGuardrails != null && savedGuardrails.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedGuardrails) as Map<String, dynamic>;
        _guardrails = GuardrailsConfig.fromJson(decoded);
      } catch (_) {
        _guardrails = const GuardrailsConfig();
      }
    }

    _walletAddress = prefs.getString(_kWalletAddress);
    _walletAuthToken = prefs.getString(_kWalletAuthToken);
    _walletLabel = prefs.getString(_kWalletLabel);
    _seenMessageIds
      ..clear()
      ..addAll(prefs.getStringList(_kSeenMessageIds) ?? const <String>[]);
    _dismissedMessageIds
      ..clear()
      ..addAll(prefs.getStringList(_kDismissedMessageIds) ?? const <String>[]);

    final savedInvestments = prefs.getString(_kInvestments);
    if (savedInvestments != null && savedInvestments.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedInvestments) as List<dynamic>;
        _investments
          ..clear()
          ..addAll(
            decoded
                .whereType<Map<String, dynamic>>()
                .map(InvestmentEntry.fromJson),
          );
      } catch (_) {
        _investments.clear();
      }
    }

    final savedSnapshots = prefs.getString(_kWalletSnapshots);
    if (savedSnapshots != null && savedSnapshots.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedSnapshots) as Map<String, dynamic>;
        _walletSnapshots.clear();
        for (final entry in decoded.entries) {
          if (entry.value is Map<String, dynamic>) {
            _walletSnapshots[entry.key] = WalletSnapshot.fromJson(
              entry.value as Map<String, dynamic>,
            );
          }
        }
      } catch (_) {
        _walletSnapshots.clear();
      }
    }

    final savedProExpiry = prefs.getString(_kProPassExpiresAt);
    if (savedProExpiry != null) {
      _proPassExpiresAt = DateTime.tryParse(savedProExpiry);
    }
    _proPassTxSignature = prefs.getString(_kProPassTxSig);

    // Preload Notepad & System Wire Google Fonts during startup loading to
    // avoid any Flash of Unstyled Content (FOUC) when notes or alerts open.
    await _preloadFonts();

    _initialized = true;
    notifyListeners();

    // Warm up live feeds + Firestore messages in parallel
    await Future.wait([
      refreshLens(currentLens, force: false),
      refreshMessages(),
    ]);
  }

  Future<void> _preloadFonts() async {
    if (!GoogleFonts.config.allowRuntimeFetching) return;
    try {
      await GoogleFonts.pendingFonts([
        NotepadDialog.notepadFont(fontSize: 21),
        SystemMessageCard.monoStyle(
          fontSize: 12,
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        SystemMessageCard.monoStyle(
          fontSize: 13.5,
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ]).timeout(const Duration(seconds: 4));
    } catch (_) {
      // Offline or unavailable font — fall back gracefully without blocking startup.
    }
  }

  Future<void> toggleThemeMode() async {
    _themeMode =
        _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kThemeMode,
      _themeMode == ThemeMode.light ? 'light' : 'dark',
    );
    notifyListeners();
  }

  Future<void> dismissSplash({bool dontShowAgain = true}) async {
    _splashDismissed = dontShowAgain;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSplashDismissed, dontShowAgain);
    notifyListeners();
  }

  Future<void> resetSplashPreference() async {
    _splashDismissed = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSplashDismissed, false);
    notifyListeners();
  }

  Future<void> saveSelectedLenses(List<String> ids) async {
    _selectedLensIds = ids.take(kMaxSelectedLenses).toList();
    _onboardingDone = true;
    _activeLensIndex = 0;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kSelectedLenses, _selectedLensIds);
    await prefs.setBool(_kOnboardingDone, true);
    notifyListeners();

    await refreshLens(currentLens, force: true);
  }

  /// Reorders the active 5 lenses via drag-and-drop and persists the new order,
  /// keeping the currently viewed lens active.
  /// Expects [newIndex] already adjusted (as supplied by `onReorderItem`).
  Future<void> reorderLenses(int oldIndex, int newIndex) async {
    final ids = activeLenses.map((l) => l.id).toList();
    if (oldIndex < 0 || oldIndex >= ids.length) return;
    final targetIndex = newIndex.clamp(0, ids.length - 1);
    if (oldIndex == targetIndex) return;

    final activeId = currentLens.id;
    final moved = ids.removeAt(oldIndex);
    ids.insert(targetIndex, moved);

    _selectedLensIds = ids;
    final nextActiveIdx = _selectedLensIds.indexOf(activeId);
    _activeLensIndex =
        nextActiveIdx >= 0 ? nextActiveIdx : 0;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kSelectedLenses, _selectedLensIds);
  }

  void setActiveLensIndex(int index) {
    if (index == _activeLensIndex) return;
    _activeLensIndex = index.clamp(0, activeLenses.length - 1);
    notifyListeners();
    refreshLens(currentLens, force: false);
  }

  Future<void> refreshLens(LensOption lens, {bool force = false}) async {
    if (lens.id == 'watchlist') {
      _feedCache[lens.id] = FeedResult(
        items: List.unmodifiable(_watchlist),
        isLive: true,
        fetchedAt: DateTime.now(),
      );
      notifyListeners();
      return;
    }

    final existing = _feedCache[lens.id];
    if (!force &&
        existing != null &&
        DateTime.now().difference(existing.fetchedAt).inSeconds < 90) {
      return;
    }

    _loadingFeed = true;
    notifyListeners();

    final result = await api.fetchTopFive(lens.backendCategory);
    _feedCache[lens.id] = result;
    _loadingFeed = false;
    _rebuildLiveGuardrailAlerts();
    notifyListeners();
  }

  Future<void> updateGuardrails(GuardrailsConfig config) async {
    _guardrails = config;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kGuardrails, jsonEncode(config.toJson()));
  }

  Future<void> connectWallet(
    String address, {
    String? authToken,
    String? label,
  }) async {
    _walletAddress = address.trim();
    _walletAuthToken = authToken;
    _walletLabel = label;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kWalletAddress, _walletAddress!);
    if (authToken != null && authToken.isNotEmpty) {
      await prefs.setString(_kWalletAuthToken, authToken);
    } else {
      await prefs.remove(_kWalletAuthToken);
    }
    if (label != null && label.isNotEmpty) {
      await prefs.setString(_kWalletLabel, label);
    } else {
      await prefs.remove(_kWalletLabel);
    }

    // Capture an initial baseline snapshot for this wallet if we don't have one yet.
    if (!_walletSnapshots.containsKey(_walletAddress!)) {
      captureWalletSnapshot();
    }
  }

  Future<void> disconnectWallet() async {
    _walletAddress = null;
    _walletAuthToken = null;
    _walletLabel = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kWalletAddress);
    await prefs.remove(_kWalletAuthToken);
    await prefs.remove(_kWalletLabel);
  }

  Future<void> markMessageSeen(String id) async {
    if (_seenMessageIds.add(id)) {
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kSeenMessageIds, _seenMessageIds.toList());
    }
  }

  /// Permanently dismisses a note/message so it neither pops up again nor
  /// remains in the Notes & Alerts list.
  Future<void> dismissMessage(String id) async {
    final addedDismissed = _dismissedMessageIds.add(id);
    final addedSeen = _seenMessageIds.add(id);
    if (addedDismissed || addedSeen) {
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _kDismissedMessageIds,
        _dismissedMessageIds.toList(),
      );
      await prefs.setStringList(_kSeenMessageIds, _seenMessageIds.toList());
    }
  }

  Future<void> markAllMessagesSeen() async {
    var changed = false;
    for (final msg in activeMessages) {
      if (_seenMessageIds.add(msg.id)) {
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kSeenMessageIds, _seenMessageIds.toList());
    }
  }

  /// Clears seen state for manual notepad notices (handy for demo replay).
  Future<void> resetSeenNotepadMessages() async {
    final notepadIds = _messages
        .where((m) => m.kind == AppMessageKind.notepad)
        .map((m) => m.id)
        .toSet();
    _seenMessageIds.removeAll(notepadIds);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kSeenMessageIds, _seenMessageIds.toList());
  }

  Future<void> addInvestment(InvestmentEntry entry) async {
    _investments.insert(0, entry);
    notifyListeners();
    await _persistInvestments();
  }

  Future<void> removeInvestment(String id) async {
    _investments.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persistInvestments();
  }

  Future<void> updateInvestmentPrice(
    String mintAddress,
    double priceUsd, {
    String? imageUrl,
  }) async {
    if (priceUsd <= 0) return;
    var changed = false;
    for (var i = 0; i < _investments.length; i++) {
      final e = _investments[i];
      if (e.mintAddress == mintAddress && !e.isClosed) {
        _investments[i] = e.copyWith(
          currentPriceUsd: priceUsd,
          imageUrl: e.imageUrl ?? imageUrl,
        );
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      await _persistInvestments();
    }
  }

  /// Locks in the exit price on an open investment entry (or all open entries
  /// for [mintAddress]) when the user sells 100% of their position.
  Future<void> closeInvestment({
    String? id,
    required String mintAddress,
    required double exitPriceUsd,
  }) async {
    if (exitPriceUsd <= 0) return;
    final now = DateTime.now();
    var changed = false;
    for (var i = 0; i < _investments.length; i++) {
      final e = _investments[i];
      final matches = id != null
          ? e.id == id
          : (e.mintAddress == mintAddress && !e.isClosed);
      if (matches && !e.isClosed) {
        _investments[i] = e.copyWith(
          currentPriceUsd: exitPriceUsd,
          exitPriceUsd: exitPriceUsd,
          closedAt: now,
        );
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      await _persistInvestments();
    }
  }

  Future<void> refreshInvestmentPrices() async {
    if (_investments.isEmpty || _refreshingInvestments) return;
    _refreshingInvestments = true;
    notifyListeners();

    try {
      final uniqueMints = _investments
          .where((e) => !e.isClosed)
          .take(10)
          .map((e) => e.mintAddress)
          .toSet();
      final latestPrices = <String, double>{};
      final latestImages = <String, String?>{};

      for (final mint in uniqueMints) {
        if (mint.length < 32) continue;
        final tok = await api.quickCheck(mint);
        if (tok.isLive && tok.priceUsd > 0) {
          latestPrices[mint] = tok.priceUsd;
          latestImages[mint] = tok.imageUrl;
        }
      }

      if (latestPrices.isNotEmpty) {
        for (var i = 0; i < _investments.length; i++) {
          final e = _investments[i];
          final price = latestPrices[e.mintAddress];
          if (price != null) {
            _investments[i] = e.copyWith(
              currentPriceUsd: price,
              imageUrl: e.imageUrl ?? latestImages[e.mintAddress],
            );
          }
        }
        await _persistInvestments();
      }
    } finally {
      _refreshingInvestments = false;
      notifyListeners();
    }
  }

  Future<void> _persistInvestments() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kInvestments,
      jsonEncode(_investments.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistWalletSnapshots() async {
    final prefs = await SharedPreferences.getInstance();
    final map = <String, dynamic>{
      for (final entry in _walletSnapshots.entries)
        entry.key: entry.value.toJson(),
    };
    await prefs.setString(_kWalletSnapshots, jsonEncode(map));
  }

  /// Marks that the user just left CoinFive to execute a swap on Jupiter so
  /// returning to the app triggers an automatic wallet balance diff.
  void markPendingSwapReturn() {
    _pendingSwapReturn = true;
  }

  /// Captures a fresh `{mint -> amount}` balance snapshot for the connected
  /// Solana wallet and stores it in SharedPreferences keyed by wallet address.
  Future<bool> captureWalletSnapshot() async {
    final wallet = _walletAddress;
    if (wallet == null || wallet.isEmpty) return false;
    final holdings = await api.fetchWalletHoldings(wallet);
    if (holdings == null) return false;
    _walletSnapshots[wallet] = WalletSnapshot(
      walletAddress: wallet,
      capturedAt: DateTime.now(),
      holdings: holdings,
    );
    await _persistWalletSnapshots();
    notifyListeners();
    return true;
  }

  static const _kSolMint = 'So11111111111111111111111111111111111111112';
  static const Map<String, String> _knownMintSymbols = {
    'So11111111111111111111111111111111111111112': 'SOL',
    'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v': 'USDC',
    'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB': 'USDT',
    'SKRbvo6Gf7GondiT3BbTfuRDPqLWei4j2Qy2NPGZhW3': 'SKR',
  };

  /// Diffs the connected wallet's live Solana balances against its last saved
  /// snapshot, auto-recording any newly bought tokens (with coin sold, amount,
  /// and CoinGecko USD valuation) into My Last 5 Investments.
  Future<WalletSyncResult> syncWalletTrades({bool fromResume = false}) async {
    if (fromResume && !_pendingSwapReturn) {
      return const WalletSyncResult(ok: true, newTrades: 0, message: '');
    }
    _pendingSwapReturn = false;

    final wallet = _walletAddress;
    if (wallet == null || wallet.isEmpty) {
      return const WalletSyncResult(
        ok: false,
        newTrades: 0,
        message: 'Connect a Solana wallet to sync trades.',
      );
    }
    if (_syncingWalletTrades) {
      return const WalletSyncResult(
        ok: false,
        newTrades: 0,
        message: 'Sync already in progress.',
      );
    }

    _syncingWalletTrades = true;
    notifyListeners();

    try {
      final after = await api.fetchWalletHoldings(wallet);
      if (after == null) {
        return const WalletSyncResult(
          ok: false,
          newTrades: 0,
          message: 'Could not reach Solana RPC to read wallet balances.',
        );
      }

      final previous = _walletSnapshots[wallet];
      if (previous == null) {
        _walletSnapshots[wallet] = WalletSnapshot(
          walletAddress: wallet,
          capturedAt: DateTime.now(),
          holdings: after,
        );
        await _persistWalletSnapshots();
        return const WalletSyncResult(
          ok: true,
          newTrades: 0,
          message: 'Baseline wallet snapshot saved. Future swaps will auto-track.',
        );
      }

      final allMints = <String>{...previous.holdings.keys, ...after.keys};
      final bought = <String, double>{};
      final sold = <String, double>{};

      for (final mint in allMints) {
        final beforeAmt = previous.holdings[mint] ?? 0;
        final afterAmt = after[mint] ?? 0;
        final delta = afterAmt - beforeAmt;
        if (delta > 1e-6) {
          bought[mint] = delta;
        } else if (delta < -1e-6) {
          sold[mint] = -delta;
        }
      }

      // Identify the primary sold asset (ignoring pure SOL tx fees < 0.002 SOL
      // when another token like USDC was sold).
      String? soldMint;
      double? soldAmount;
      final nonSolSold = sold.entries.where((e) => e.key != _kSolMint).toList();
      if (nonSolSold.isNotEmpty) {
        nonSolSold.sort((a, b) => b.value.compareTo(a.value));
        soldMint = nonSolSold.first.key;
        soldAmount = nonSolSold.first.value;
      } else if (sold.containsKey(_kSolMint) && sold[_kSolMint]! > 0.002) {
        soldMint = _kSolMint;
        soldAmount = sold[_kSolMint]!;
      }

      String? soldSymbol;
      if (soldMint != null) {
        soldSymbol = _knownMintSymbols[soldMint];
        if (soldSymbol == null) {
          final soldTok = await api.quickCheck(soldMint);
          soldSymbol = soldTok.symbol;
        }
      }

      var added = 0;
      for (final entry in bought.entries.take(5)) {
        final mint = entry.key;
        final qtyBought = entry.value;
        // Skip tiny SOL rent refunds
        if (mint == _kSolMint && qtyBought < 0.003) continue;

        final tok = await api.quickCheck(mint);
        final priceUsd = tok.priceUsd > 0 ? tok.priceUsd : 0.0001;
        final amountUsd = qtyBought * priceUsd;
        if (amountUsd < 0.01) continue;

        _investments.insert(
          0,
          InvestmentEntry(
            id: '${DateTime.now().millisecondsSinceEpoch}_${tok.symbol}',
            symbol: tok.symbol,
            name: tok.name,
            mintAddress: mint,
            entryPriceUsd: priceUsd,
            currentPriceUsd: priceUsd,
            amountUsd: amountUsd,
            timestamp: DateTime.now(),
            imageUrl: tok.imageUrl,
            walletAddress: wallet,
            soldSymbol: soldSymbol,
            soldAmount: soldAmount,
            boughtQuantity: qtyBought,
            isAutoSynced: true,
          ),
        );
        added++;
      }

      _walletSnapshots[wallet] = WalletSnapshot(
        walletAddress: wallet,
        capturedAt: DateTime.now(),
        holdings: after,
      );
      await _persistWalletSnapshots();
      if (added > 0) {
        await _persistInvestments();
      }

      return WalletSyncResult(
        ok: true,
        newTrades: added,
        message: added == 0
            ? 'Wallet snapshot updated — no new buys detected.'
            : 'Synced $added new trade${added == 1 ? '' : 's'} from wallet.',
      );
    } finally {
      _syncingWalletTrades = false;
      notifyListeners();
    }
  }

  Future<void> activateProPass({
    required Duration duration,
    required String txSignature,
  }) async {
    _proPassExpiresAt = DateTime.now().add(duration);
    _proPassTxSignature = txSignature;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kProPassExpiresAt,
      _proPassExpiresAt!.toIso8601String(),
    );
    await prefs.setString(_kProPassTxSig, txSignature);
  }

  /// Fetches active Firestore `messages/{messageId}` notices and merges them
  /// with live on-device Guardrail alerts.
  Future<void> refreshMessages() async {
    final remote = await api.fetchMessages(walletAddress: _walletAddress);
    if (remote.isNotEmpty) {
      _messages.removeWhere((m) => m.kind == AppMessageKind.notepad);
      for (final msg in remote.reversed) {
        _messages.removeWhere((existing) => existing.id == msg.id);
        _messages.insert(0, msg);
      }
    } else {
      _seedFallbackNotepadIfEmpty();
    }
    _messagesLoaded = true;
    _rebuildLiveGuardrailAlerts();
    notifyListeners();
  }

  /// Builds real, live on-device System Wire alerts from the currently loaded
  /// CoinGecko feeds against the user's active 5 Guardrails (zero fake prices).
  void _rebuildLiveGuardrailAlerts() {
    _messages.removeWhere((m) => m.id.startsWith('live-guardrail-'));

    final liveTokens = <String, TokenItem>{};
    for (final feed in _feedCache.values) {
      if (!feed.isLive) continue;
      for (final tok in feed.items) {
        liveTokens[tok.mintAddress] = tok;
      }
    }
    if (liveTokens.isEmpty) return;

    final flaggedRows = <List<String>>[];
    for (final tok in liveTokens.values) {
      final eval = _guardrails.evaluate(tok);
      if (eval.activeCount > 0 && eval.passedCount < eval.activeCount) {
        flaggedRows.add([
          tok.symbol,
          TokenItem.formatCompactUsd(tok.liquidityUsd),
          tok.formattedChange,
          '${eval.passedCount}/${eval.activeCount}',
        ]);
      }
    }

    if (flaggedRows.isNotEmpty) {
      _messages.add(
        AppMessage(
          id: 'live-guardrail-watch',
          kind: AppMessageKind.system,
          title: 'LIVE GUARDRAIL WATCH · ${flaggedRows.length} FLAGGED',
          body:
              'Tokens in your active live CoinGecko feeds that currently miss one or more of your 5 Guardrails:',
          createdAt: DateTime.now(),
          severity: flaggedRows.length >= 3
              ? MessageSeverity.alert
              : MessageSeverity.watch,
          sourceLabel: 'On-Device Guardrails · Live',
          table: MessageTableData(
            headers: const ['TOKEN', 'LIQ', '24H %', 'PASS'],
            rows: flaggedRows.take(5).toList(),
          ),
        ),
      );
    }
  }

  void _seedFallbackNotepadIfEmpty() {
    final hasNotepad = _messages.any((m) => m.kind == AppMessageKind.notepad);
    if (hasNotepad) return;
    final now = DateTime.now();
    _messages.insert(
      0,
      AppMessage(
        id: 'note-2026-12-11-preview',
        kind: AppMessageKind.notepad,
        title: 'Quick Note from CoinFive',
        body:
            'Welcome to CoinFive on Solana Seeker!\n\n'
            'We keep every lens to 5 tokens so you can read the shape of a market in seconds — not spreadsheets.\n\n'
            'Tap any token left-side for its 5-axis Pentagon, or right-side for the wider OHLCV price chart.\n\n'
            'As always: informational only — NFA / DYOR.',
        createdAt: now,
        startsAt: now.subtract(const Duration(days: 1)),
        expiresAt: now.add(const Duration(days: 14)),
        showOnceOnStartup: true,
        sourceLabel: 'CoinFive Desk · Shown once',
      ),
    );
  }

  bool isWatched(String mintAddress) =>
      _watchlist.any((t) => t.mintAddress == mintAddress);

  /// Returns null on success, or an error string if the 5-slot cap is full.
  Future<String?> toggleWatch(TokenItem token) async {
    final idx =
        _watchlist.indexWhere((t) => t.mintAddress == token.mintAddress);
    if (idx >= 0) {
      _watchlist.removeAt(idx);
    } else {
      if (_watchlist.length >= kMaxWatchlistTokens) {
        return 'Your 5 Watchlist slots are full. Drop one to add ${token.symbol}.';
      }
      _watchlist.insert(0, token);
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _kWatchlistMints,
      _watchlist.map((t) => t.mintAddress).toList(),
    );

    _feedCache['watchlist'] = FeedResult(
      items: List.unmodifiable(_watchlist),
      isLive: true,
      fetchedAt: DateTime.now(),
    );
    notifyListeners();
    return null;
  }
}
