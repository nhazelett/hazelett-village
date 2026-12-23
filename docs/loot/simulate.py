"""Check the loot numbers in docs/loot.md. Plain Python, no arguments.

The Deep Wood part copies the creature counts in DeepWood::Make and the drops in
ACampMode::DeepFell as of December 22, 2026. Update both together.
"""
import math
import random
import statistics

R = random.Random(20261222)
TOP = 25


def cast(level):
    """Thornlings (with the Old Stump's two helpers), Wisps and Mossbacks in one trip."""
    thornlings = 3 + (level >= 3) + (level >= 6) + 2 + (level >= 4) + 2 + 2
    wisps = 3 + (level >= 4) + 2 + (level >= 5)
    mossbacks = 1 + (level >= 5) + 1
    return thornlings, wisps, mossbacks


def trip(level, spare=0):
    thornlings, wisps, mossbacks = cast(level)
    return {
        'heartwood': 3 + level // 4 + spare,
        'thorns': sum(1 + (R.random() < .04 * level) for _ in range(thornlings)),
        'glow': wisps,
        'tusk': sum(R.random() < .3 + .02 * level for _ in range(mossbacks)),
        'fiber': sum(R.random() < .5 for _ in range(thornlings)),
        'moss_hide': mossbacks,
    }


def price(level):
    """DeepWood::Reforge."""
    return {'heartwood': 2 + level // 4, 'thorns': 6 + min(level // 3, 3), 'glow': 4,
            'tusk': 0 if (level + 1) % 5 else 1}


def climb(spare=0):
    """Win trips at levels 1, 2, 3... and reforge whenever the goods allow it."""
    pouch = dict.fromkeys(trip(1), 0)
    sword, wins, dry = 1, 0, 0
    while sword < TOP:
        wins += 1
        for item, count in trip(min(wins, TOP), spare).items():
            pouch[item] += count
        before = sword
        while sword < TOP and all(pouch[i] >= n for i, n in price(sword).items()):
            for item, count in price(sword).items():
                pouch[item] -= count
            sword += 1
        dry += sword == before
    return wins, dry, pouch


def vest(level):
    """Proposed price of one trail vest level."""
    return {'moss_hide': 2, 'fiber': 3}


def vest_keeps_up():
    """Trips it takes to raise the vest 24 levels, one trip a level at the pace of the sword."""
    pouch = {'moss_hide': 0, 'fiber': 0}
    level, wins = 1, 0
    while level < TOP:
        wins += 1
        for item, count in trip(min(wins, TOP)).items():
            if item in pouch:
                pouch[item] += count
        while level < TOP and all(pouch[i] >= n for i, n in vest(level).items()):
            for item, count in vest(level).items():
                pouch[item] -= count
            level += 1
    return wins, pouch


def tries(chance, sure_by):
    n = 1
    while n < sure_by and R.random() >= chance:
        n += 1
    return n


def joined(level, slope):
    """Today's straight line to level 25, then 3.5% a level."""
    return (1 + slope * (min(level, TOP) - 1)) * 1.035 ** max(0, level - TOP)


def straight(level, slope):
    return 1 + slope * (level - 1)


def chain_hits(life, power):
    """Light hits (10, 10, 12, 14, repeating) to bring a creature down."""
    cuts, n = (10, 10, 12, 14), 0
    while life > 0:
        life -= math.floor(cuts[n % 4] * power + .5)
        n += 1
    return n


def main():
    print('SWORD 1 TO 25, ONE PLAYER, 20,000 CLIMBS')
    for spare in (-1, 0):
        runs = [climb(spare) for _ in range(20000)]
        left = {i: round(statistics.mean(r[2][i] for r in runs)) for i in runs[0][2]}
        print(f'  heartwood {3 + spare} + level/4: {statistics.mean(r[0] for r in runs):.1f} trips,',
              f'{sum(r[1] > 0 for r in runs) / len(runs):.1%} hit a trip that paid for no level, left over {left}')

    runs = [vest_keeps_up() for _ in range(20000)]
    print(f"VEST 1 TO 25: {statistics.mean(r[0] for r in runs):.1f} trips, slowest {max(r[0] for r in runs)}")

    print('LUCK, 200,000 TRIES EACH')
    for name, chance, sure in (
            ('red box, per hard run', .31, 4), ('Thornling plushie, per kill', 1 / 40, 80),
            ('Wisp plushie, per kill', 1 / 25, 50), ('Mossback plushie, per kill', 1 / 10, 20),
            ('giant Old Stump plushie, per win', 1 / 8, 16), ('acorn, per win', .12, 16),
            ('found weapon, per win', 1 / 5, 8), ('found pattern, per win', 1 / 6, 8)):
        got = sorted(tries(chance, sure) for _ in range(200000))
        print(f'  {name}: average {statistics.mean(got):.1f}, half by {got[100000]}, sure by {sure}.',
              f'Without the promise, 1 player in 20 waits past {math.floor(math.log(.05) / math.log(1 - chance))}')

    print('A TRIP 5 LEVELS ABOVE YOUR SWORD: HOW MUCH TOUGHER THAN AN EVEN ONE')
    for level in (10, 25, 50, 100, 140):
        row = [f(level + 5, .12) / f(level, .12) - 1 for f in (straight, joined)]
        print(f'  sword {level}: straight line {row[0]:.0%}, joined curve {row[1]:.0%}')

    print('LIGHT HITS ON A THORNLING / OLD STUMP, SWORD LEVEL = TRIP LEVEL, AND WITH THE NEXT LEVEL')
    for level in (1, 2, 5, 10, 24):
        row = []
        for base in (35, 200):
            life = math.floor(base * joined(level, .12) + .5)
            row += [chain_hits(life, joined(level, .15)), chain_hits(life, joined(level + 1, .15))]
        print(f'  level {level}: {row[0]} -> {row[1]}, {row[2]} -> {row[3]}')


if __name__ == '__main__':
    main()
