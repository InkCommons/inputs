# Offline checks with synthetic input: unit tests, the GTK panel under Xvfb and
# the Wayland input method in a private headless sway session.
{ runCommand, inkcommons-linux-input, sway-unwrapped, xvfb-run, dejavu_fonts, makeFontsConf }:

runCommand "inkcommons-linux-input-checks"
{
  nativeBuildInputs = [ inkcommons-linux-input sway-unwrapped xvfb-run ];
  FONTCONFIG_FILE = makeFontsConf { fontDirectories = [ dejavu_fonts ]; };
  NO_AT_BRIDGE = "1";
} ''
  export HOME=$TMPDIR
  cp -r ${inkcommons-linux-input}/share/inkcommons-inputs src
  chmod -R u+w src
  cd src/desktop/linux
  inkcommons-python -m unittest discover -s . -p 'test_*.py'
  xvfb-run -a inkcommons-python tests/toolbar.py
  PYTHON=inkcommons-python sh wayland-test.sh
  touch $out
''
