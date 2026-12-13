import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

// Define a custom Form widget.
class TrackInfoWidget extends StatefulWidget {
  const TrackInfoWidget({
    super.key,
    required Track oldTrack,
    required Track newTrack,
  }) : _oldTrack = oldTrack,
       _newTrack = newTrack;

  final Track _oldTrack;
  final Track _newTrack;

  @override
  TrackInfoWidgetState createState() {
    return TrackInfoWidgetState();
  }
}

class TrackInfoWidgetState extends State<TrackInfoWidget> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleTextController;
  late final TextEditingController _artistTextController;

  bool hasChangedTitle() {
    return widget._newTrack.title != widget._oldTrack.title;
  }

  bool hasChangedArtist() {
    return widget._newTrack.artist != widget._oldTrack.artist;
  }

  @override
  void initState() {
    super.initState();
    _titleTextController = TextEditingController(text: widget._oldTrack.title);
    _artistTextController = TextEditingController(text: widget._oldTrack.artist);
  }

  @override
  void dispose() {
    // Clean up the controller when the widget is disposed.
    _titleTextController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, child) {
        return Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // ------------- TRACK TITLE -------------
              Row(
                children: [
                  Text(hasChangedTitle() ? "Title*: " : "Title: "),
                  Expanded(
                    child: TextFormField(
                      controller: _titleTextController,
                      onChanged: (value) => setState(() {
                        widget._newTrack.title = value;
                      }),
                      decoration: const InputDecoration(
                        hintText: "Enter track title",
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter some text';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),

              // ------------- ARTIST NAME -------------
              Row(
                children: [
                  Text(hasChangedArtist() ? "Artist*: " : "Artist: "),
                  Expanded(
                    child: TextFormField(
                      controller: _artistTextController,
                      onChanged: (value) => setState(() {
                        widget._newTrack.artist = value;
                      }),
                      decoration: const InputDecoration(
                        hintText: "Enter artist name",
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter some text';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
