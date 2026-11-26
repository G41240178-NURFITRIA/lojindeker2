import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../core/services/article_service.dart';

/// Layar Pemutar Video Edukasi YouTube di Dalam Aplikasi D-Care
/// Mendukung Android, iOS, dan Web (Chrome) tanpa keluar dari aplikasi D-Care.
class InAppYoutubePlayerScreen extends StatefulWidget {
  final AdminArticleModel article;

  const InAppYoutubePlayerScreen({
    super.key,
    required this.article,
  });

  @override
  State<InAppYoutubePlayerScreen> createState() =>
      _InAppYoutubePlayerScreenState();
}

class _InAppYoutubePlayerScreenState extends State<InAppYoutubePlayerScreen> {
  static const Color _primaryPink = Color(0xFFD81B60);
  static const Color _softPinkBg = Color(0xFFFFF0F5);
  static const Color _borderPink = Color(0xFFF8BBD0);
  static const Color _ytRed = Color(0xFFE53935);

  late AdminArticleModel _activeArticle;
  late YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    _activeArticle = widget.article;
    final videoId = _resolveVideoId(_activeArticle);
    _controller = YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        strictRelatedVideos: true,
        enableCaption: true,
        captionLanguage: 'id',
        interfaceLanguage: 'id',
        playsInline: true,
        color: 'red',
      ),
    );
  }

  String _resolveVideoId(AdminArticleModel art) {
    if (art.youtubeVideoId.trim().isNotEmpty) {
      return art.youtubeVideoId.trim();
    }
    return ArticleService.extractYoutubeVideoId(
          art.youtubeUrl.isNotEmpty ? art.youtubeUrl : art.sourceUrl,
        ) ??
        '';
  }

  void _switchVideo(AdminArticleModel nextArticle) {
    final nextId = _resolveVideoId(nextArticle);
    if (nextId.isEmpty) return;
    setState(() {
      _activeArticle = nextArticle;
    });
    _controller.loadVideoById(videoId: nextId);
  }

  Future<void> _openInExternalYoutube() async {
    final vid = _resolveVideoId(_activeArticle);
    final rawUrl = _activeArticle.youtubeUrl.trim().isNotEmpty
        ? _activeArticle.youtubeUrl.trim()
        : (vid.isNotEmpty
            ? 'https://www.youtube.com/watch?v=$vid'
            : _activeArticle.sourceUrl.trim());
    if (rawUrl.isEmpty) return;
    final uri = Uri.tryParse(rawUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final videoId = _resolveVideoId(_activeArticle);

    return Scaffold(
      backgroundColor: _softPinkBg,
      appBar: AppBar(
        backgroundColor: _primaryPink,
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.play_circle_filled_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Video Edukasi D-Care',
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Tooltip(
            message: 'Buka di YouTube (cadangan jika video dibatasi embed)',
            child: TextButton.icon(
              onPressed: _openInExternalYoutube,
              icon: const Icon(
                Icons.open_in_new_rounded,
                size: 15,
                color: Colors.white,
              ),
              label: Text(
                'YouTube',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // ── 1. PEMUTAR VIDEO YOUTUBE IN-APP (16:9) ──
          Container(
            width: double.infinity,
            color: Colors.black,
            child: videoId.isEmpty
                ? AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.videocam_off_rounded,
                            color: Colors.white54,
                            size: 42,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Link video YouTube tidak valid.',
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : YoutubePlayer(
                    controller: _controller,
                    aspectRatio: 16 / 9,
                    backgroundColor: Colors.black,
                  ),
          ),

          // ── 2. STATUS BAR & KONTROL CEPAT IN-APP ──
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: _borderPink, width: 1),
              ),
            ),
            child: YoutubeValueBuilder(
              controller: _controller,
              builder: (context, value) {
                final isPlaying = value.playerState == PlayerState.playing;
                final hasError = value.hasError;

                return Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: hasError
                            ? Colors.orange.shade50
                            : const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: hasError
                                  ? Colors.orange.shade700
                                  : const Color(0xFF2E7D32),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            hasError
                                ? 'Embed dibatasi pemilik video'
                                : (isPlaying
                                    ? 'Sedang diputar di D-Care'
                                    : 'Siap diputar di D-Care'),
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: hasError
                                  ? Colors.orange.shade800
                                  : const Color(0xFF2E7D32),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (hasError)
                      InkWell(
                        onTap: _openInExternalYoutube,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _ytRed,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.open_in_new_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Tonton di YouTube',
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else ...[
                      InkWell(
                        onTap: () {
                          if (isPlaying) {
                            _controller.pauseVideo();
                          } else {
                            _controller.playVideo();
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFCE4EC),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 15,
                                color: _primaryPink,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isPlaying ? 'Jeda' : 'Putar',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _primaryPink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () {
                          _controller.seekTo(seconds: 0, allowSeekAhead: true);
                          _controller.playVideo();
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(5.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFCF8F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _borderPink),
                          ),
                          child: const Icon(
                            Icons.replay_rounded,
                            size: 15,
                            color: _primaryPink,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),

          // ── 3. DETAIL VIDEO & VIDEO EDUKASI LAINNYA ──
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Card Informasi Utama Video
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _borderPink),
                      boxShadow: [
                        BoxShadow(
                          color: _primaryPink.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: _ytRed.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.smart_display_rounded,
                                    size: 13,
                                    color: _ytRed,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Video YouTube',
                                    style: GoogleFonts.poppins(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: _ytRed,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: _primaryPink.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _activeArticle.category,
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: _primaryPink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _activeArticle.title,
                          style: GoogleFonts.poppins(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF141414),
                            height: 1.35,
                          ),
                        ),
                        if (_activeArticle.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            _activeArticle.subtitle,
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              color: const Color(0xFF555555),
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (_activeArticle.author.isNotEmpty ||
                            _activeArticle.sourceName.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFCF8F9),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _borderPink.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.ondemand_video_rounded,
                                  size: 16,
                                  color: _ytRed,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Channel: ${_activeArticle.author.isNotEmpty ? _activeArticle.author : _activeArticle.sourceName}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF212121),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_activeArticle.content.trim().isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            'Catatan & Ringkasan Edukasi',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _primaryPink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _activeArticle.content.trim(),
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              color: const Color(0xFF333333),
                              height: 1.65,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Daftar Video Edukasi Lainnya (Real-Time dari Firestore)
                  StreamBuilder<List<AdminArticleModel>>(
                    stream: ArticleService.instance.streamArticles(),
                    builder: (context, snapshot) {
                      final otherVideos = (snapshot.data ?? [])
                          .where((a) => a.isVideo && a.id != _activeArticle.id)
                          .toList();
                      if (otherVideos.isEmpty) {
                        return const SizedBox.shrink();
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Video Edukasi Lainnya',
                                style: GoogleFonts.poppins(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF141414),
                                ),
                              ),
                              Text(
                                '${otherVideos.length} video',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _primaryPink,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ...otherVideos.map(
                            (vid) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  onTap: () => _switchVideo(vid),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: _borderPink.withValues(alpha: 0.8),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 116,
                                          height: 68,
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              buildArticleThumbnailWidget(
                                                imageUrl: vid.effectiveImageUrl,
                                                height: 68,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              Container(
                                                decoration: BoxDecoration(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.25),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                              ),
                                              Center(
                                                child: Container(
                                                  width: 30,
                                                  height: 30,
                                                  decoration: BoxDecoration(
                                                    color: _ytRed
                                                        .withValues(alpha: 0.92),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(
                                                    Icons.play_arrow_rounded,
                                                    color: Colors.white,
                                                    size: 20,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: _primaryPink
                                                      .withValues(alpha: 0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  vid.category,
                                                  style: GoogleFonts.poppins(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: _primaryPink,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                vid.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color:
                                                      const Color(0xFF1F1F1F),
                                                  height: 1.25,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                vid.author.isNotEmpty
                                                    ? vid.author
                                                    : (vid.sourceName.isNotEmpty
                                                        ? vid.sourceName
                                                        : 'YouTube'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 10.5,
                                                  color:
                                                      const Color(0xFF757575),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
