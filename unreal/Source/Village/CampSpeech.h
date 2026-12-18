#pragma once
#include <cstddef>

// Map the current caption to broad speaking shapes. The line owns the time
// window, so punctuation, a changed word or a late join never retimes a shot.
namespace CampSpeech
{
    struct Shape
    {
        float Jaw=0,Round=0,Wide=0,Press=0,Tongue=0;
        Shape Blend(Shape B,float T) const
        {
            const float S=T*T*(3-2*T);
            return {Jaw+(B.Jaw-Jaw)*S,Round+(B.Round-Round)*S,Wide+(B.Wide-Wide)*S,
                Press+(B.Press-Press)*S,Tongue+(B.Tongue-Tongue)*S};
        }
    };

    struct Sound
    {
        float Beats;
        Shape Lips;
    };

    constexpr unsigned Lower(unsigned C) { return C>='A' && C<='Z' ? C+32 : C; }
    constexpr bool Letter(unsigned C) { return C>='a' && C<='z'; }

    inline Sound Read(unsigned C,unsigned Next,unsigned Previous,bool& Pair)
    {
        Pair=Letter(C) && C==Next;
        if (C=='o' && (Next=='o' || Next=='u' || Next=='w'))
        {
            Pair=true;
            return {1.78f,{.46f,.91f}};
        }
        if ((C=='e' && (Next=='e' || Next=='a')) || (C=='a' && (Next=='i' || Next=='y')))
        {
            Pair=true;
            return {1.64f,{.32f,0,.81f}};
        }
        if (Next=='h' && (C=='t' || C=='s' || C=='c'))
        {
            Pair=true;
            return {1.04f,{.21f,.28f,.06f,0,C=='t'?.79f:.06f}};
        }
        switch (C)
        {
            case 'a': return {1.52f,{.86f,0,.16f}};
            case 'e':
                if (!Letter(Next) && (Previous=='k' || Previous=='l' || Previous=='t' ||
                    Previous=='n' || Previous=='v' || Previous=='s')) return {};
                return {1.33f,{.43f,0,.63f}};
            case 'i': case 'y': return {1.22f,{.37f,0,.66f}};
            case 'o': return {1.57f,{.73f,.78f}};
            case 'u': return {1.35f,{.47f,.58f}};
            case 'w': return {.86f,{.21f,.87f}};
            case 'r': return {.77f,{.29f,.35f}};
            case 'm': case 'p': case 'b': return {1.10f,{0,0,0,.84f}};
            case 'f': case 'v': return {.98f,{.09f,0,.41f,.4f}};
            case 't': case 'd': case 'l': case 'n': return {.81f,{.24f,0,.16f,0,.61f}};
            case 's': case 'z': case 'x': return {.96f,{.12f,0,.56f,.15f}};
            case ' ': return {.52f,{.075f}};
            case ',': case '-': return {1.52f,{}};
            case '.': case '?': case '!': return {2.22f,{}};
            default: return Letter(C) ? Sound{.79f,{.31f,0,.15f}} : Sound{};
        }
    }

    template<typename Char>
    Shape At(const Char* Text,double Fraction)
    {
        if (!Text || !(Fraction>0 && Fraction<1)) return {};
        // Two short passes use no heap and make seeking independent of the
        // previous frame, including replay and return from a saved bookmark.
        float Total=0;
        for (int Pass=0;Pass<2;++Pass)
        {
            const float Now=Total*float(Fraction);
            float Cursor=0,Last=0;
            Shape From;
            for (std::size_t I=0;Text[I];++I)
            {
                bool Pair=false;
                const auto S=Read(Lower(Text[I]),Lower(Text[I+1]),I?Lower(Text[I-1]):0,Pair);
                if (Pair) ++I;
                if (S.Beats<=0) continue;
                const float Center=Cursor+S.Beats*.5f;
                if (Pass && Now<=Center)
                    return From.Blend(S.Lips,(Now-Last)/(Center-Last));
                From=S.Lips;
                Last=Center;
                Cursor+=S.Beats;
            }
            if (!Cursor) return {};
            if (Pass) return From.Blend({},(Now-Last)/(Cursor-Last));
            Total=Cursor;
        }
        return {};
    }
}
