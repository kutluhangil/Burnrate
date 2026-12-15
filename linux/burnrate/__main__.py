import sys

from .popup import ensure_preloaded

ensure_preloaded()  # before GTK loads: the tray drop-down needs gtk4-layer-shell first

from .ui.app import main  # noqa: E402

sys.exit(main())
