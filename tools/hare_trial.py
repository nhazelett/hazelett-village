"""Replay the handover and track lesson with the host watching Wren and the hare."""
from st4a_trial import *

def run():
    start(4)
    lesson()
    snap('10-trail-side',[-30,1.6,76],[-30,.85,72])
    # The first three caps are 5.5 metres from the gate on the outbound left.
    snap('11-caps-front',[-245.76,.73,28.7],[-245.76,.26,26.5])
    snap('11-caps-side',[-243.8,.79,26.6],[-245.76,.24,26.5])
    g.stop()

if __name__=='__main__':execute(run)
