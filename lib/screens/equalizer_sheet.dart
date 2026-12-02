import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../services/audio_handler.dart';

class EqualizerSheet extends StatefulWidget {
  final StreamAudioHandler audioHandler;
  const EqualizerSheet({super.key, required this.audioHandler});

  @override
  State<EqualizerSheet> createState() => _EqualizerSheetState();
}

class _EqualizerSheetState extends State<EqualizerSheet> {
  final List<String> _presets = [
    'Flat',
    'Bass Boost',
    'Pop',
    'Rock',
    'Jazz',
    'Vocal',
    'Treble Boost',
  ];

  String _formatFreq(double hz) {
    if (hz >= 1000) {
      return '${(hz / 1000).toStringAsFixed(1)}kHz';
    }
    return '${hz.round()}Hz';
  }

  @override
  Widget build(BuildContext context) {
    final eq = widget.audioHandler.equalizer;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      decoration: const BoxDecoration(
        color: Color(0xFF141820),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: FutureBuilder<AndroidEqualizerParameters>(
        future: eq.parameters,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const SizedBox(
              height: 280,
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final params = snapshot.data!;
          final bands = params.bands;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Audio Equalizer',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  Switch(
                    activeColor: Colors.tealAccent,
                    value: eq.enabled,
                    onChanged: (val) async {
                      await widget.audioHandler.setEqEnabled(val);
                      setState(() {});
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _presets.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final preset = _presets[index];
                    final selected = widget.audioHandler.activePreset == preset;
                    return ChoiceChip(
                      label: Text(preset),
                      selected: selected,
                      selectedColor: Colors.tealAccent.withOpacity(0.25),
                      onSelected: (_) async {
                        await widget.audioHandler.applyPreset(preset);
                        setState(() {});
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 210,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: bands.map((band) {
                    return Column(
                      children: [
                        Text(
                          '${band.gain.toStringAsFixed(1)}dB',
                          style: const TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: Slider(
                              activeColor: eq.enabled ? Colors.tealAccent : Colors.grey,
                              min: params.minDecibels,
                              max: params.maxDecibels,
                              value: band.gain.clamp(params.minDecibels, params.maxDecibels),
                              onChanged: eq.enabled
                                  ? (val) async {
                                      await widget.audioHandler.setBandGain(band.index, val);
                                      setState(() {});
                                    }
                                  : null,
                            ),
                          ),
                        ),
                        Text(
                          _formatFreq(band.centerFrequency),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
              const Divider(height: 28, color: Colors.white12),
              Row(
                children: [
                  const Icon(Icons.volume_up_rounded, color: Colors.tealAccent),
                  const SizedBox(width: 10),
                  const Text('Bass & Volume Boost'),
                  const Spacer(),
                  Text(
                    '+${widget.audioHandler.currentLoudnessDb.toStringAsFixed(1)} dB',
                    style: const TextStyle(
                      color: Colors.tealAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Slider(
                activeColor: Colors.tealAccent,
                min: 0.0,
                max: 15.0,
                value: widget.audioHandler.currentLoudnessDb,
                onChanged: (val) async {
                  await widget.audioHandler.setLoudnessGain(val);
                  setState(() {});
                },
              ),
            ],
          );
        },
      ),
    );
  }
}