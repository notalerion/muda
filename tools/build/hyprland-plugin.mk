# SPDX-License-Identifier: GPL-3.0-or-later
# A plugin of Hyprland, built against the installed headers: NAME, OBJECTS and, beside Hyprland, PACKAGES are said before the include
# It lies in tools/build because made_of (bin/muda.d/parts.sh) counts that folder for every part
HERE     := $(dir $(lastword $(MAKEFILE_LIST)))
CXX      := g++
CXXFLAGS += -fPIC -fno-gnu-unique -O2 -ffile-prefix-map=$(CURDIR)=. -std=c++26 -Wall -Wextra -Wno-unused-parameter -I$(HERE)
CXXFLAGS += $(shell pkg-config --cflags hyprland $(PACKAGES))
OUT      ?= $(NAME).so

MAKEFLAGS += -j$(or $(JOBS),2)

$(OUT): $(OBJECTS)
	$(CXX) -shared $^ -o $(NAME).linked $(if $(PACKAGES),$(shell pkg-config --libs $(PACKAGES)))
	$(HERE)put-hyprland-plugin $(NAME).linked $@
	rm -f $(NAME).linked

# Always: new headers of Hyprland do not touch our sources
%.o: %.cpp FORCE
	$(CXX) $(CXXFLAGS) -c $< -o $@

FORCE:

.PHONY: FORCE
