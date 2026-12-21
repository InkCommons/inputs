import gi, sys
gi.require_version('IBus','1.0')
from gi.repository import IBus, GLib
IBus.init()
bus=IBus.Bus()
context=bus.create_input_context('inkcommons-test')
context.set_capabilities(int(IBus.Capabilite.FOCUS | IBus.Capabilite.PREEDIT_TEXT))
loop=GLib.MainLoop()
received=[]
def committed(_context,text):
    received.append(text.get_text()); print('IBus commit:',repr(received[-1]),flush=True)
    if len(received) == 2: loop.quit()
context.connect('commit-text',committed)
context.focus_in()
print('Set engine:',bus.set_global_engine('inkcommons-handwriting'),flush=True)
context.set_engine('inkcommons-handwriting')
GLib.timeout_add_seconds(45, lambda: (loop.quit(), False)[1])
loop.run()
context.focus_out()
if len(received) != 2 or not received[0] or received[1] != ' ': sys.exit('Expected a candidate followed by a space')
