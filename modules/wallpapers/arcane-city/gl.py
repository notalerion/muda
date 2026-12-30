# SPDX-License-Identifier: GPL-3.0-or-later
"""OpenGL without a window (EGL, no display server) and the few helpers the painting needs."""
import ctypes
import os
import pathlib

os.environ["PYOPENGL_PLATFORM"] = "egl"
import numpy as np
from OpenGL.EGL import *
from OpenGL.GL import *

HERE = pathlib.Path(__file__).parent


def start():
    """Refuses the card of a desktop: long paint jobs there reset the GPU and took a whole session down (2026-12-30)."""
    if not (os.path.isdir("/content") and "COLAB_RELEASE_TAG" in os.environ) and os.environ.get("ARCANE_CITY_GPU") != "this-machine-has-no-desktop":
        raise SystemExit("Not here: this hangs the GPU a desktop runs on. Render on Colab, see on_colab.py")
    find = ctypes.CDLL("libEGL.so.1").eglGetProcAddress
    find.restype, find.argtypes = ctypes.c_void_p, [ctypes.c_char_p]
    kind = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_uint, ctypes.c_void_p, ctypes.c_void_p)
    # The first card itself (NVIDIA on Colab knows no other way without a display)
    devices, found = (ctypes.c_void_p * 8)(), ctypes.c_int()
    ctypes.CFUNCTYPE(ctypes.c_uint, ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p)(find(b"eglQueryDevicesEXT"))(8, devices, ctypes.byref(found))
    if not found.value:
        raise SystemExit("no EGL device")
    display = ctypes.cast(kind(find(b"eglGetPlatformDisplayEXT"))(0x313F, devices[0], None), EGLDisplay)
    eglInitialize(display, ctypes.c_long(), ctypes.c_long())
    eglBindAPI(EGL_OPENGL_API)
    configs, count = (EGLConfig * 1)(), ctypes.c_long()
    wanted = (EGLint * 5)(EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_BIT, EGL_NONE)
    eglChooseConfig(display, wanted, configs, 1, count)
    version = (EGLint * 7)(0x3098, 4, 0x30FB, 5, 0x30FD, 1, EGL_NONE)
    context = eglCreateContext(display, configs[0], EGL_NO_CONTEXT, version)
    eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, context)
    print("card:", glGetString(GL_RENDERER).decode(), flush=True)
    glBindVertexArray(glGenVertexArrays(1))
    glPixelStorei(GL_PACK_ALIGNMENT, 1)


def _source(name):
    return (HERE / "shaders" / name).read_text()


class Program:
    def __init__(self, vert, frag):
        self.id = glCreateProgram()
        self.places = {}
        for kind, name in ((GL_VERTEX_SHADER, vert), (GL_FRAGMENT_SHADER, frag)):
            shader = glCreateShader(kind)
            glShaderSource(shader, "#version 450 core\n" + _source("lib.glsl") + "\n#line 1\n" + _source(name))
            glCompileShader(shader)
            if not glGetShaderiv(shader, GL_COMPILE_STATUS):
                raise SystemExit(f"{name}: {glGetShaderInfoLog(shader).decode()}")
            glAttachShader(self.id, shader)
        glLinkProgram(self.id)
        if not glGetProgramiv(self.id, GL_LINK_STATUS):
            raise SystemExit(f"{vert}+{frag}: {glGetProgramInfoLog(self.id).decode()}")

    def use(self, **values):
        glUseProgram(self.id)
        unit = 0
        for name, value in values.items():
            place = self.places.setdefault(name, glGetUniformLocation(self.id, name))
            if isinstance(value, Texture):
                glActiveTexture(GL_TEXTURE0 + unit)
                glBindTexture(GL_TEXTURE_2D, value.id)
                glUniform1i(place, unit)
                unit += 1
            elif isinstance(value, np.ndarray) and value.shape == (4, 4):
                glUniformMatrix4fv(place, 1, GL_TRUE, value.astype(np.float32))
            elif isinstance(value, int):
                glUniform1i(place, value)
            elif isinstance(value, float):
                glUniform1f(place, value)
            else:
                [None, None, glUniform2f, glUniform3f, glUniform4f][len(value)](place, *map(float, value))


class Texture:
    def __init__(self, w, h, form=GL_RGBA16F, smooth=True, levels=1):
        self.w, self.h, self.levels = w, h, levels
        self.id = glGenTextures(1)
        glBindTexture(GL_TEXTURE_2D, self.id)
        glTexStorage2D(GL_TEXTURE_2D, levels, form, w, h)
        low = GL_LINEAR_MIPMAP_LINEAR if levels > 1 else GL_LINEAR if smooth else GL_NEAREST
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, low)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR if smooth else GL_NEAREST)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)

    def mips(self):
        glBindTexture(GL_TEXTURE_2D, self.id)
        glGenerateMipmap(GL_TEXTURE_2D)


class Target:
    def __init__(self, textures, depth=None):
        self.w, self.h = (textures[0] if textures else depth).w, (textures[0] if textures else depth).h
        self.textures = textures
        self.id = glGenFramebuffers(1)
        glBindFramebuffer(GL_FRAMEBUFFER, self.id)
        for i, t in enumerate(textures):
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0 + i, GL_TEXTURE_2D, t.id, 0)
        if depth:
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, depth.id, 0)
        glDrawBuffers(max(1, len(textures)), [GL_COLOR_ATTACHMENT0 + i for i in range(len(textures))] or [GL_NONE])
        assert glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE

    def bind(self):
        glBindFramebuffer(GL_FRAMEBUFFER, self.id)
        glViewport(0, 0, self.w, self.h)

    def read(self):
        self.bind()
        glReadBuffer(GL_COLOR_ATTACHMENT0)
        data = glReadPixels(0, 0, self.w, self.h, GL_RGB, GL_UNSIGNED_BYTE)
        return np.frombuffer(data, np.uint8).reshape(self.h, self.w, 3)[::-1]


def fill(target, program, tiles=1, **values):
    """A shader over the whole target, in tiles so that no single job holds the GPU for long."""
    target.bind()
    glDisable(GL_DEPTH_TEST)
    program.use(size=(target.w, target.h), **values)
    glEnable(GL_SCISSOR_TEST)
    for ty in range(tiles):
        for tx in range(tiles):
            x0, x1 = target.w * tx // tiles, target.w * (tx + 1) // tiles
            y0, y1 = target.h * ty // tiles, target.h * (ty + 1) // tiles
            glScissor(x0, y0, x1 - x0, y1 - y0)
            glDrawArrays(GL_TRIANGLES, 0, 3)
            if tiles > 1:
                glFinish()
    glDisable(GL_SCISSOR_TEST)


def storage(index, data):
    name = glGenBuffers(1)
    data = np.ascontiguousarray(data, np.float32)
    glBindBuffer(GL_SHADER_STORAGE_BUFFER, name)
    glBufferData(GL_SHADER_STORAGE_BUFFER, data.nbytes, data, GL_STATIC_DRAW)
    return name
