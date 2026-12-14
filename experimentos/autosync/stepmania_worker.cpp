// Replay adapter for StepMania v5.1.0-b2 AutoSync Song, standard single timing.
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <limits>
#include <numeric>
#include <set>
#include <string>
#include <vector>
using namespace std;
using RString = string;
enum AutosyncType { AutosyncType_Off, AutosyncType_Tempo, AutosyncType_Machine, AutosyncType_Song };
struct TimingData {
    float m_fBeat0OffsetInSeconds = 0;
    bool empty() const { return true; }
};
struct Steps { TimingData m_Timing; };
struct Song {
    TimingData m_SongTiming;
    vector<Steps*> steps;
    const vector<Steps*>& GetAllSteps() const { return steps; }
};
struct Options {
    AutosyncType m_AutosyncType = AutosyncType_Song;
    const Options& GetCurrent() const { return *this; }
};
struct GameState {
    Song* m_pCurSong;
    Options m_SongOptions;
    bool IsCourseMode() const { return false; }
};
struct Pref {
    float value = 0;
    void Set(float v) { value = v; }
    operator float() const { return value; }
};
struct PrefsManager { Pref m_fGlobalOffsetSeconds; };
struct Message {
    bool applied;
    bool GetValue() const { return applied; }
};
struct ScreenManager {
    int decision = 0;
    void SystemMessage(bool applied) { decision = applied ? 1 : -1; }
};
static Song song;
static GameState game{&song, {}};
static PrefsManager prefs;
static ScreenManager screen;
static GameState* GAMESTATE = &game;
static PrefsManager* PREFSMAN = &prefs;
static ScreenManager* SCREENMAN = &screen;
static const Message AUTOSYNC_CORRECTION_APPLIED{true}, AUTOSYNC_CORRECTION_NOT_APPLIED{false};
#define FOREACH(Type, collection, it) for(auto it=(collection).begin(); it!=(collection).end(); ++it)
#define FAIL_M(msg) std::abort()
#include "stepmania_upstream.inc"
int AdjustSync::s_iAutosyncOffsetSample = 0;
float AdjustSync::s_fAutosyncOffset[AdjustSync::OFFSET_SAMPLE_COUNT] = {};
float AdjustSync::s_fStandardDeviation = 0;
vector<pair<float,float>> AdjustSync::s_vAutosyncTempoData;

struct Event {
    int id, lane;
    double chart_ms, key_ms;
    bool pressed;
};
struct Block { int id; double applied_ms, sigma_ms; bool accepted; };

static float chart_time(const Event& e) {
    const float nominal = static_cast<float>(e.chart_ms / 1000.0);
    return nominal - song.m_SongTiming.m_fBeat0OffsetInSeconds;
}
static double effective_ms() {
    return -1000.0 * song.m_SongTiming.m_fBeat0OffsetInSeconds;
}

static void run(const vector<Event>& events, double initial) {
    // A single non-course song. No split timing, global offset, rate or clocks to infer.
    song.m_SongTiming.m_fBeat0OffsetInSeconds = static_cast<float>(-initial / 1000.0);
    AdjustSync::s_iAutosyncOffsetSample = 0;
    AdjustSync::s_fStandardDeviation = 0;
    vector<Block> completed;
    int eligible = 0, omitted = 0, accepted = 0;
    double previous_key = -numeric_limits<double>::infinity();
    vector<vector<int>> by_lane(4);
    for(int j=0; j<static_cast<int>(events.size()); ++j)
        by_lane[events[j].lane].push_back(j);
    for(int j=0; j<static_cast<int>(events.size()); ++j) {
        const auto& e = events[j];
        if(!e.pressed) { ++omitted; continue; }
        if(e.key_ms <= previous_key) throw runtime_error("overlapping or unordered key times");
        previous_key = e.key_ms;
        const float key = static_cast<float>(e.key_ms / 1000.0);
        const float target = chart_time(e);
        const float residual = target - key;  // Player.cpp with rate=1 and supplied event clock.
        // With isolated monophonic taps, the designated note is the only possible
        // source of an eligible event. Reject ambiguous traces rather than assuming.
        const auto& lane = by_lane[e.lane];
        auto it = lower_bound(lane.begin(), lane.end(), j);
        for(auto neighbor : {-1,1}) {
            auto pos = distance(lane.begin(),it) + neighbor;
            if(pos>=0 && pos<static_cast<decltype(pos)>(lane.size()) &&
               fabsf(chart_time(events[lane[pos]])-key) <= 0.090f)
                throw runtime_error("another note enters this event's W3 window");
        }
        if(fabsf(residual)>0.090f) continue;
        ++eligible;
        screen.decision = 0;
        AdjustSync::HandleAutosync(residual, target);
        if(screen.decision) {
            const bool applied = screen.decision == 1;
            if(applied) ++accepted;
            completed.push_back({e.id,effective_ms(),1000.0*AdjustSync::s_fStandardDeviation,applied});
        }
    }
    cout << "{\"offset\":" << effective_ms() << ",\"eligible\":" << eligible
         << ",\"omitted\":" << omitted << ",\"partial\":" << AdjustSync::s_iAutosyncOffsetSample
         << ",\"blocks\":" << completed.size() << ",\"rejections\":" << completed.size()-accepted
         << ",\"history\":[";
    bool first = true;
    for(const auto& b:completed) {
        if(!b.accepted) continue;
        if(!first) cout << ',';
        first = false;
        cout << '[' << b.id << ',' << b.applied_ms << ']';
    }
    cout << "],\"block_log\":[";
    for(size_t n=0;n<completed.size();++n) {
        auto& b = completed[n];
        if(n) cout << ',';
        cout << '[' << b.id << ',' << b.sigma_ms << ',' << (b.accepted?"true":"false") << ']';
    }
    cout << "]}" << endl;
}

int main() {
    cout << setprecision(numeric_limits<double>::max_digits10);
    int count;
    double initial;
    while(cin >> count >> initial) {
        if(count<0) return 2;
        vector<Event> events(count);
        for(auto& e : events)
            if(!(cin >> e.id >> e.lane >> e.chart_ms >> e.pressed >> e.key_ms) ||
                e.lane<0 || e.lane>3) return 3;
        try { run(events,initial); }
        catch(const exception& ex) { cout << "{\"error\":\"" << ex.what() << "\"}" << endl; }
    }
}
