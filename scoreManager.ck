@import {"base.ck", "events.ck", "logger.ck", "scoreParser.ck", "utils.ck"}
@import {"HashMap", "smuck"}

public class ScoreManager extends Base {
    -1 => int PREV_SCORE;
    1 => int NEXT_SCORE;

    Score currScore;
    ezScorePlayer player;

    int currScoreIdx;
    string openDirName;
    string scoreFiles[];

    FileIO fio;
    HashMap @ metadata;

    // Lighting parameters
    int noteColorMap[];

    fun @construct() {
        spork ~ this.run() @=> Shred runShred;
        spork ~ this.keyHandling() @=> Shred keyHandlingShred;
        spork ~ this.scorePosTracker() @=> Shred scorePosTrackerShred;
        spork ~ this.updateScorePos() @=> Shred updateScorePosShred;
        this.addShreds([runShred, keyHandlingShred, scorePosTrackerShred, updateScorePosShred]);
    }

    fun void openDirectory(string dirName) {
        if (!this.fio.open(dirName)) {
            Logger.error("Unable to open directory: " + dirName);
            return;
        }

        if (this.fio.isDir()) {
            dirName => this.openDirName;

            // Check for Metadata file
            true => int useDirList;
            this.fio.dirList() @=> string dirFiles[];

            if (Utils.inList("meta.json", dirFiles)) {
                HashMap.fromJsonFile(Utils.joinPath(this.openDirName, "meta.json")) @=> this.metadata;
                if (this.metadata != null && this.metadata.has("order")) {
                    Logger.debug("Using meta.json file for track order");
                    this.metadata.get("order") @=> HashMap trackOrder;

                    string scoreFiles[0];
                    for (int i; i < trackOrder.intKeys().size(); i++) {
                        if (Utils.inList(trackOrder.getStr(i), dirFiles)) {
                            scoreFiles << trackOrder.getStr(i);
                        }
                    }

                    false => useDirList;
                    scoreFiles @=> this.scoreFiles;
                }
            }

            if (useDirList) {
                Logger.debug("Using dir list for track order");
                this.fio.dirList() @=> this.scoreFiles;
            }
        } else {
            // Single file, split up directory and filename
            dirName.rfind("/") => int slashIdx;
            if (slashIdx == -1) {
                Logger.error("Not a valid filename: " + dirName);
                return;
            }

            dirName.substring(slashIdx + 1) => string filename;
            dirName.substring(0, slashIdx) => this.openDirName;
            [filename] @=> this.scoreFiles;
            Logger.debug("Dir: " + this.openDirName + ", Filename: " + filename);
        }

        if (this.scoreFiles.size() < 1) {
            Logger.warn("Empty directory: " + this.openDirName);
            return;
        }

        this.currScore.parse(Utils.joinPath(this.openDirName, this.scoreFiles[this.currScoreIdx]));
        if (!this.currScore.good) {
            return;
        }

        Events.scoreInfoEvent.set(this.currScore.name, this.currScore.durationSecs());
        Events.scoreInfoEvent.broadcast();

        // Set up ScorePlayer
        this.currScore.connectInstruments(this.noteColorMap);
        this.player.score(this.currScore.score);
        this.player.instruments(this.currScore.instruments);
        this.currScore.printScore();
    }

    fun void run() {
        while (true) {
            Events.scorePlayerEvent => now;

            if (Events.scorePlayerEvent.eventType == ScorePlayerEvent.PLAY) {
                this.play();
            } else if (Events.scorePlayerEvent.eventType == ScorePlayerEvent.PAUSE) {
                this.pause();
            } else if (Events.scorePlayerEvent.eventType == ScorePlayerEvent.NEXT) {
                this.next();
            } else if (Events.scorePlayerEvent.eventType == ScorePlayerEvent.PREV) {
                this.prev();
            }
        }
    }

    fun void keyHandling() {
        while (true) {
            if (GWindow.keyDown(GWindow.KEY_SPACE)) {
                if (this.player.isPlaying()) {
                    this.pause();
                } else {
                    this.play();
                }
            } else if (GWindow.keyDown(GWindow.KEY_RIGHT)) {
                this.next();
            } else if (GWindow.keyDown(GWindow.KEY_LEFT)) {
                this.prev();
            }

            GG.nextFrame() => now;
        }
    }

    fun void play() {
        if (!this.player.isPlaying()) {
            <<< "Play the piece?" >>>;
            this.player.play();
            Events.playToggleEvent.signalOn();
        }
    }

    fun void pause() {
        if (this.player.isPlaying()) {
            <<< "PAUSE PAUSE the piece?" >>>;
            this.player.pause();
            Events.playToggleEvent.signalOff();
        }
    }

    fun void next() {
        if (this.player.isPlaying()) {
            this.player.stop();
        }

        this.updateCurrentScore(this.NEXT_SCORE);
        this.player.play();
        Events.playToggleEvent.signalOn();
    }

    fun void prev() {
        if (this.player.pos() > 1.) {
            if (this.player.isPlaying()) {
                this.player.stop();
                0 => this.player.pos;

                Events.playToggleEvent.signalOn();
                this.player.play();
            } else {
                0 => this.player.pos;
                Events.playToggleEvent.signalOff();

                Events.scorePosEvent.set(0., this.player.endPos());
                Events.scorePosEvent.signal();
            }
        } else {
            this.updateCurrentScore(this.PREV_SCORE);
            Events.playToggleEvent.signalOn();
            this.player.play();
        }
    }

    fun void updateCurrentScore(int delta) {
        delta +=> this.currScoreIdx;
        if (this.currScoreIdx < 0) {
            this.scoreFiles.size() + this.currScoreIdx => this.currScoreIdx;
        }

        this.scoreFiles.size() %=> this.currScoreIdx;
        <<< "Current score Idx:", this.currScoreIdx >>>;

        // Disconnect current instruments from DAC
        this.currScore.disconnectInstruments();

        // Parse new scores
        this.currScore.parse(Utils.joinPath(this.openDirName, scoreFiles[this.currScoreIdx]));
        this.currScore.connectInstruments(this.noteColorMap);
        this.player.score(this.currScore.score);
        this.player.instruments(this.currScore.instruments);
        0 => this.player.pos;

        Events.scoreInfoEvent.set(this.currScore.name, this.currScore.durationSecs());
        Events.scoreInfoEvent.broadcast();
    }

    fun void scorePosTracker() {
        while (true) {
            if (this.currScore.loaded) {
                if (this.player.isPlaying()) {
                    Events.scorePosEvent.set(this.player.pos(), this.player.endPos());
                    Events.scorePosEvent.signal();
                } else {
                    if (this.player.pos() >= this.player.endPos()) {
                        this.next();
                    }
                }
            }

            25::ms => now;
        }
    }

    fun void updateScorePos() {
        while (true) {
            Events.seekerChangeEvent => now;
            Std.scalef(Events.seekerChangeEvent.pos, 0., 1., this.player.startPos(), this.player.endPos()) => float newScorePos;
            newScorePos => this.player.pos;
        }
    }

    fun void setNoteColorMap(int noteColorMap[]) {
        // If using LED lights, set the NoteColorMap that is used by CVInstruments
        noteColorMap @=> this.noteColorMap;
    }
}
