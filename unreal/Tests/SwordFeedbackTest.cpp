#include "../Source/Village/SwordFeedback.h"
#include "../Source/Village/StumpMotion.h"
#if defined(NDEBUG)
#error Enable assertions for the sword feedback tests.
#endif
#include <cassert>
#include <cstdio>

using namespace BladeRules;

constexpr bool RollBeats()
{
    const auto Start=SwordFeedback::Shoulder(0.);
    const auto Tuck=SwordFeedback::Shoulder(.21);
    const auto Finish=SwordFeedback::Shoulder(Moves[Dodge].Duration);
    if (Start.Turn!=0. || Start.Enter!=1. || Start.Exit!=0.) return false;
    if (Tuck.Brace!=1. || Tuck.Fold!=1. || Tuck.Push!=0. || Tuck.Plant!=0.) return false;
    if (Finish.Turn!=1. || Finish.Exit!=1. || Finish.Enter!=0. || Finish.Fold!=0.) return false;
    for (int Hz:{24,30,40,50,60,75,90,120,144})
    {
        auto Last=Start;
        for (int K=1;K<=int(Hz*Moves[Dodge].Duration)+1;++K)
        {
            const auto Next=SwordFeedback::Shoulder(double(K)/Hz);
            if (Next.Turn<Last.Turn || Next.Enter>Last.Enter || Next.Exit<Last.Exit) return false;
            if (Next.Enter*Next.Exit!=0. || Next.Push*Next.Plant!=0.) return false;
            Last=Next;
        }
    }
    return true;
}
static_assert(RollBeats());

constexpr bool Breaks()
{
    StumpMotion::Bark Fight,Rejoin;
    if (Fight.Observe(200,200) || Fight.Observe(151,200)) return false;
    if (Fight.Observe(150,200)!=1 || Fight.Observe(150,200) || Fight.Lost!=1) return false;
    if (Rejoin.Observe(150,200) || Rejoin.Lost!=1) return false;
    if (Rejoin.Observe(50,200)!=2 || Rejoin.Lost!=3 || Rejoin.Observe(0,200)) return false;
    if (Fight.Observe(0,200)!=2 || Fight.Observe(0,200)) return false;
    if (Fight.Observe(256,256) || Fight.Lost || Fight.Observe(128,256)!=2) return false;
    if (StumpMotion::Bark{}.Observe(0,200)) return false;
    return StumpMotion::Bloom(0.)==0. && StumpMotion::Bloom(StumpMotion::Splinter)==1. &&
        StumpMotion::Collapse(0.)==0. && StumpMotion::Collapse(1.)==1. && StumpMotion::Bloom(1.)==0.;
}
static_assert(Breaks());

constexpr bool ClearWarning()
{
    for (bool Red:{false,true})
    {
        const auto Move=Red?StumpSweep:StumpStomp;
        const auto Early=StumpMotion::Swing(Red,Move.Warning-.2);
        const auto Contact=StumpMotion::Swing(Red,Move.Contact());
        const auto Rest=StumpMotion::Swing(Red,Move.Length());
        if (Early.Pull<.9 || Early.Glow<.7 || Early.Drop!=0. || Early.Pass>-.91) return false;
        if (Contact.Drop!=1. || Contact.Pull!=0. || Contact.Land<.75 || Contact.Pass!=0.) return false;
        if (Rest.Reach+Rest.Glow+Rest.Drop!=0. || Rest.Pass!=0.) return false;
        for (int Hz:{24,30,40,50,60,75,90,120,144})
        {
            const double Dt=1./Hz;
            const auto Lead=StumpMotion::Swing(Red,Move.Contact()-Dt);
            const auto Past=StumpMotion::Swing(Red,Move.Contact()+Dt);
            if (Lead.Pass>=0. || Past.Pass<=0. || Lead.Drop>=Contact.Drop || Past.Land<.9) return false;
        }
    }
    return true;
}
static_assert(ClearWarning());

constexpr bool ConfirmedWave()
{
    SwordFeedback::HeavySwing Host,Guest;
    if (Host.Observe(Slash,Heavy,1.)) return false;
    if (Guest.Observe(Contact,Heavy,1.)) return false;
    if (!Host.Observe(Contact,Heavy,1.)) return false;
    if (Host.Observe(Contact,Heavy,1.)) return false;
    if (Guest.Observe(Slash,Heavy,2.)) return false;
    if (Guest.Observe(Contact,Heavy,2.2)) return false;
    if (Guest.Observe(Slash,Light4,3.)) return false;
    if (Guest.Observe(Contact,Light4,3.)) return false;
    return !Guest.Observe(Slash,Heavy,4.) && Guest.Observe(Contact,Heavy,4.05);
}
static_assert(ConfirmedWave());
static_assert(SwordFeedback::FollowBlade(Heavy,1.,Bruise,1.));
static_assert(SwordFeedback::FollowBlade(Heavy,1.,Bruise,1.05));
static_assert(!SwordFeedback::FollowBlade(Heavy,1.,Bruise,1.5));
static_assert(!SwordFeedback::FollowBlade(Heavy,1.,Ring,1.03));
static_assert(!SwordFeedback::FollowBlade(Heavy,1.,Skip,1.03));
static_assert(!SwordFeedback::FollowBlade(Light1,1.,Bruise,1.));

constexpr bool ReadyOnly()
{
    SwordFeedback::Preparation Cue;
    for (int Key:{Press,Raise,Roll})
    {
        Cue.Request(Key,100.,true,1.);
        Cue.Request(Key==Press?Release:Lower,100.,true,1.);
        if (Cue.Button!=Key || Cue.Sample(1.,.016,true)<=0. || Cue.Sample(1.08,.016,true)!=1.) return false;
        if (Cue.Sample(1.1,.016,false)!=0. || Cue.Sample(1.12,.016,true)!=0.) return false;
        Cue.Request(Key,100.,false,2.);
        if (Cue.Button) return false;
        Cue.Request(Key,100.,true,2.);
        Cue.Request(Cancel,100.,true,2.08);
        if (Cue.Sample(2.1,.016,true)!=0.) return false;
        Cue.Request(Key,100.,true,3.);
        if (Cue.Sample(3.2,.016,true)>=.5 || Cue.Sample(3.25,.016,true)!=0.) return false;
    }
    Cue.Request(Roll,Moves[Dodge].Cost-1,true,4.);
    if (Cue.Button) return false;
    Cue.Request(Press,Moves[Light1].Cost-1,true,5.);
    if (Cue.Button) return false;
    Cue.Request(Raise,0.,true,6.);
    return Cue.Button==Raise && Cue.Sample(5.9,.016,true)==0.;
}
static_assert(ReadyOnly());

constexpr bool DelayedStrike()
{
    SwordFeedback::ContactPose Pose;
    const float First=Pose.Sample(Heavy,.8f,.783f,1.,1.784,1.8);
    const float Second=Pose.Sample(Heavy,.817f,First,1.,1.784,1.817);
    return First>=.783f && Second>=First && Second<=.817f &&
        Pose.Sample(Heavy,1.73f,Second,1.,1.784,2.73)==1.73f;
}
static_assert(DelayedStrike());

int main()
{
    // Compare the rendered animation clock with monotonic samples of the
    // host clock. A receipt just between two frames must never turn a
    // planted boot or a descending blade back toward its wind-up.
    constexpr double Start=12.75;
    assert(ReadyOnly());
    std::puts("PASS guest preparation, release, cancel, denied action, energy, timeout and clock reset");
    assert(ConfirmedWave() && DelayedStrike());
    std::puts("PASS one ground wave for two targets, none for a miss, spell or another player");
    int Runs=0;
    for (int Hz:{24,30,40,50,60,75,90,120,144})
    for (int Act=Light1;Act<=ReturnCut;++Act)
    for (int N=0;N<3 && Moves[Act].Contact(N)>0.;++N)
    for (int Lag=0;Lag<=140;++Lag)
    for (int Phase=0;Phase<4;++Phase)
    {
        const auto& Cut=Moves[Act];
        const double Beat=Cut.Contact(N);
        const double Stamp=Start+Beat+Lag*.001;
        const double End=std::min(Cut.Duration,LastContact(Act)+ContactHold(Act)*2.1+.043);
        SwordFeedback::ContactPose Pose;
        float Previous=0.f;
        for (int I=0;I<=int(Cut.Duration*Hz)+1;++I)
        {
            const double Time=(I+Phase*.25)/Hz;
            const float Raw=float(Time);
            const float Shown=Pose.Sample(Act,Raw,Previous,Start,Stamp,Start+Time);
            assert(std::isfinite(Shown) && Shown>=Previous-1.e-6f && Shown<=Raw+1.e-6f);
            if (Start+Time<Stamp || Raw>=End || Act==Leap)
                assert(Shown==Raw);
            if (Lag==0 && Act>Light4 && Act!=Leap && Time>=Beat && Time<=Beat+ContactHold(Act))
                assert(std::abs(Shown-Beat)<1.e-6);
            Previous=Shown;
        }
        ++Runs;
    }
    std::printf("PASS %d contact schedules, 24-144 Hz, four frame offsets, zero to 140 ms late, no steps backward\n",Runs);
    SwordFeedback::ContactPose Pose;
    const double Hit=Start+Moves[Heavy].First;
    assert(Pose.Sample(Heavy,.8f,.783f,Start,Hit+.064,Start+.8)>=.783f);
    SwordFeedback::ContactPose OnTime;
    float Frame=OnTime.Sample(Heavy,.733f,.717f,Start,Hit,Start+.733);
    assert(std::abs(Frame-.72f)<1.e-6f);
    Frame=OnTime.Sample(Heavy,1.15f,Frame,Start,Hit,Start+1.15);
    assert(std::abs(Frame-.72f)<1.e-6f);
    Frame=OnTime.Sample(Heavy,1.24f,Frame,Start,Hit,Start+1.24);
    assert(std::abs(Frame-.80f)<1.e-6f);
    assert(Pose.Sample(Guard,.05f,.5f,Start,Hit,Hit)==.05f);
    assert(Pose.Sample(Dodge,.01f,.5f,Start,Hit,Hit)==.01f);
    assert(Pose.Sample(Heavy,.721f,.717f,Start,Start-.1,Start+.721)==.721f);
    assert(Pose.Sample(Ready,.05f,.5f,Start,Hit,Hit)==.05f);
    std::puts("PASS late heavy, on-time hold, immediate defense, old contact and return to ready");
}
