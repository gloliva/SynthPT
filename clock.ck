@import {"base.ck", "events.ck"}


public class Clock extends Base {
    float tempo;
    int PPQN;

    Step pulse(0.);
    Step gate(0.);

    fun @construct() {
        Clock(24);
    }

    fun @construct(int PPQN) {
        PPQN => this.PPQN;
        120. => this.tempo;

        // Connect to DAC
        this.pulse => dac.chan(14);
        this.gate => dac.chan(15);

        spork ~ this.updateGate() @=> Shred updateGateShred;
        spork ~ this.updateTempo() @=> Shred updateTempoShred;
        spork ~ this.outputPulse() @=> Shred outputPulseShred;
        this.addShreds([updateGateShred, updateTempoShred, outputPulseShred]);
    }

    fun void start() {
        0.8 => this.gate.next;
    }

    fun void stop() {
        0.0 => this.gate.next;
    }

    fun void updateGate() {
        while (true) {
            Events.playToggleEvent => now;

            if (Events.playToggleEvent.val == 1) {
                this.start();
            } else {
                this.stop();
            }
        }
    }

    fun void updateTempo() {
        while (true) {
            Events.clockTempoEvent => now;
            Events.clockTempoEvent.tempo => this.tempo;
        }
    }

    fun void outputPulse() {
        while (true) {
            0.5 => this.pulse.next;
            this.pulseDur() => now;

            0.0 => this.pulse.next;
            this.pulseDur() => now;
        }
    }

    fun dur pulseDur() {
        return (30.0 / (this.tempo * this.PPQN))::second;
    }
}