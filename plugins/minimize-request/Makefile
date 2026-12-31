# Hyprland plugin: turn application minimize requests into window.minimize.
# Build against the installed Hyprland headers with the matching C++ compiler.
CXX      ?= g++
CXXFLAGS += -shared -fPIC -fno-gnu-unique -O2 -g -ffile-prefix-map=$(CURDIR)=. -std=c++26 -Wall -Wextra -Wno-unused-parameter
CXXFLAGS += $(shell pkg-config --cflags hyprland)
OUT      := minimize-request.so
STAMP    := minimize-request.built-for

MAKEFLAGS += -j2

all: $(OUT)

# Always rebuild: Hyprland header updates do not touch main.cpp, and a stale
# .so or missing stamp would leave minimize-request disabled after an upgrade.
%.o: %.cpp FORCE
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(OUT): main.o flight.o
	$(CXX) $(CXXFLAGS) $^ -o $@.new
	rm -f $(STAMP)
	mv $@.new $@
	printf '#include <hyprland/src/version.h>\nGIT_COMMIT_HASH\n' | $(CXX) -E $$(pkg-config --cflags hyprland) -x c++ - | tail -n1 | tr -d '"' > $(STAMP).new
	stat -c %s $@ >> $(STAMP).new
	mv $(STAMP).new $(STAMP)

# Reload in a running Hyprland instance after rebuilding.
reload: $(OUT)
	-hyprctl plugin unload $(abspath $(OUT))
	hyprctl plugin load $(abspath $(OUT))

clean:
	rm -f *.o $(OUT) $(OUT).new $(STAMP) $(STAMP).new

FORCE:

.PHONY: all reload clean FORCE
