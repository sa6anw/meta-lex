#include <fontconfig/fontconfig.h>
#include <ft2build.h>
#include FT_FREETYPE_H
#include <linux/fb.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

#define FBDEV "/dev/fb0"
#define CELL_W 10
#define CELL_H 20

typedef struct {
    int fd, width, height, stride;
    size_t size;
    uint16_t *pixels;
} FB;

static uint16_t rgb565(uint8_t r, uint8_t g, uint8_t b) {
    return (uint16_t)(((r & 0xf8) << 8) | ((g & 0xfc) << 3) | (b >> 3));
}

static void blend(FB *fb, int x, int y, uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
    if (!a || x < 0 || y < 0 || x >= fb->width || y >= fb->height) return;
    uint16_t old = fb->pixels[(size_t)y * fb->stride + x];
    uint8_t or = (uint8_t)(((old >> 11) & 31) * 255 / 31);
    uint8_t og = (uint8_t)(((old >> 5) & 63) * 255 / 63);
    uint8_t ob = (uint8_t)((old & 31) * 255 / 31);
    uint8_t nr = (uint8_t)((r*a + or*(255-a))/255);
    uint8_t ng = (uint8_t)((g*a + og*(255-a))/255);
    uint8_t nb = (uint8_t)((b*a + ob*(255-a))/255);
    fb->pixels[(size_t)y * fb->stride + x] = rgb565(nr, ng, nb);
}

static int fb_open(FB *fb) {
    struct fb_fix_screeninfo fi;
    struct fb_var_screeninfo vi;
    memset(fb, 0, sizeof(*fb));
    fb->fd = open(FBDEV, O_RDWR);
    if (fb->fd < 0) { perror(FBDEV); return -1; }
    if (ioctl(fb->fd, FBIOGET_FSCREENINFO, &fi) < 0) { perror("FBIOGET_FSCREENINFO"); return -1; }
    if (ioctl(fb->fd, FBIOGET_VSCREENINFO, &vi) < 0) { perror("FBIOGET_VSCREENINFO"); return -1; }
    if (vi.bits_per_pixel != 16) {
        fprintf(stderr, "Expected 16 bpp, got %u\n", vi.bits_per_pixel);
        return -1;
    }
    fb->width = vi.xres;
    fb->height = vi.yres;
    fb->stride = fi.line_length / 2;
    fb->size = (size_t)fi.line_length * vi.yres;
    fb->pixels = mmap(NULL, fb->size, PROT_READ|PROT_WRITE, MAP_SHARED, fb->fd, 0);
    if (fb->pixels == MAP_FAILED) { perror("mmap"); return -1; }
    fprintf(stderr, "fb0: %dx%d, stride=%d pixels\n", fb->width, fb->height, fb->stride);
    return 0;
}

static void fb_close(FB *fb) {
    if (fb->pixels && fb->pixels != MAP_FAILED) munmap(fb->pixels, fb->size);
    if (fb->fd >= 0) close(fb->fd);
}

static void clear(FB *fb) {
    uint16_t c = rgb565(8, 10, 14);
    for (int y=0; y<fb->height; y++)
        for (int x=0; x<fb->width; x++)
            fb->pixels[(size_t)y*fb->stride+x] = c;
}

static char *find_font(const char *pattern_text) {
    FcPattern *p = FcNameParse((const FcChar8 *)pattern_text);
    FcConfigSubstitute(NULL, p, FcMatchPattern);
    FcDefaultSubstitute(p);
    FcResult r;
    FcPattern *m = FcFontMatch(NULL, p, &r);
    FcPatternDestroy(p);
    if (!m || r != FcResultMatch) { if (m) FcPatternDestroy(m); return NULL; }
    FcChar8 *file = NULL;
    if (FcPatternGetString(m, FC_FILE, 0, &file) != FcResultMatch) {
        FcPatternDestroy(m); return NULL;
    }
    char *out = strdup((const char *)file);
    FcPatternDestroy(m);
    return out;
}

static int next_utf8(const char **s, uint32_t *cp) {
    const unsigned char *p=(const unsigned char *)*s;
    if (!*p) return 0;
    if (p[0]<0x80) { *cp=p[0]; *s+=1; return 1; }
    if ((p[0]&0xe0)==0xc0 && p[1]) {
        *cp=((p[0]&0x1f)<<6)|(p[1]&0x3f); *s+=2; return 1;
    }
    if ((p[0]&0xf0)==0xe0 && p[1] && p[2]) {
        *cp=((p[0]&0x0f)<<12)|((p[1]&0x3f)<<6)|(p[2]&0x3f); *s+=3; return 1;
    }
    if ((p[0]&0xf8)==0xf0 && p[1] && p[2] && p[3]) {
        *cp=((p[0]&7)<<18)|((p[1]&0x3f)<<12)|((p[2]&0x3f)<<6)|(p[3]&0x3f); *s+=4; return 1;
    }
    *cp=0xfffd; *s+=1; return 1;
}

static int emoji_cp(uint32_t c) {
    return (c>=0x1f000 && c<=0x1faff) || (c>=0x2600 && c<=0x27ff) ||
           c==0x00a9 || c==0x00ae || c==0x203c || c==0x2049 ||
           c==0x2122 || c==0x2139 || c==0x3030 || c==0x303d ||
           c==0x3297 || c==0x3299;
}

static void draw_glyph(FB *fb, FT_Face face, uint32_t cp, int x, int y, int color) {
    int flags=FT_LOAD_RENDER | (color ? FT_LOAD_COLOR : 0);
    if (FT_Load_Char(face, cp, flags)) return;
    FT_GlyphSlot g=face->glyph;
    FT_Bitmap *bm=&g->bitmap;
    int ox=x+(CELL_W-(int)bm->width)/2+g->bitmap_left;
    int baseline=y+17;
    int oy=baseline-g->bitmap_top;

    for (unsigned yy=0; yy<bm->rows; yy++) {
        const unsigned char *row=bm->buffer+yy*bm->pitch;
        for (unsigned xx=0; xx<bm->width; xx++) {
            uint8_t r=235,gc=235,b=235,a=0;
            if (bm->pixel_mode==FT_PIXEL_MODE_BGRA) {
                const unsigned char *q=row+xx*4;
                b=q[0]; gc=q[1]; r=q[2]; a=q[3];
            } else if (bm->pixel_mode==FT_PIXEL_MODE_GRAY) {
                a=row[xx];
            } else {
                a=row[xx] ? 255 : 0;
            }
            blend(fb,ox+(int)xx,oy+(int)yy,r,gc,b,a);
        }
    }
}

static void draw_text(FB *fb, FT_Face normal, FT_Face emoji, const char *s, int row) {
    const char *p=s;
    int col=0, y=4+row*CELL_H;
    while (*p && col<fb->width/CELL_W) {
        uint32_t cp; next_utf8(&p,&cp);
        if (cp=='\n') { row++; y=4+row*CELL_H; col=0; continue; }
        FT_Face f=(emoji && emoji_cp(cp)) ? emoji : normal;
        int color=(f==emoji);
        draw_glyph(fb,f,cp,4+col*CELL_W,y,color);
        int adv=f->glyph->advance.x>>6;
        col += adv>CELL_W ? (adv+CELL_W-1)/CELL_W : 1;
    }
}

int main(void) {
    FB fb;
    if (fb_open(&fb)<0) return 1;

    FT_Library ft;
    if (FT_Init_FreeType(&ft)) { fprintf(stderr,"FreeType init failed\n"); return 1; }

    FcInit();
    char *normal_path=find_font("monospace");
    char *emoji_path=find_font("Noto Color Emoji");
    fprintf(stderr,"normal: %s\n",normal_path?normal_path:"NOT FOUND");
    fprintf(stderr,"emoji:  %s\n",emoji_path?emoji_path:"NOT FOUND");

    FT_Face normal=NULL, emoji=NULL;
    if (!normal_path || FT_New_Face(ft,normal_path,0,&normal)) {
        fprintf(stderr,"Could not open normal font\n"); return 1;
    }
    if (emoji_path && !FT_New_Face(ft,emoji_path,0,&emoji))
        FT_Set_Pixel_Sizes(emoji,0,16);
    FT_Set_Pixel_Sizes(normal,0,16);

    clear(&fb);
    draw_text(&fb,normal,emoji,"Lyra terminal PoC",0);
    draw_text(&fb,normal,emoji,"Normal: åäö € -> ✓",2);
    draw_text(&fb,normal,emoji,"Emoji:",4);
    draw_text(&fb,normal,emoji,"😀 😃 😄 😁 😂",5);
    draw_text(&fb,normal,emoji,"🚀 🔥 ⭐ ❤️",6);
    draw_text(&fb,normal,emoji,"👍 👎 👍🏽",7);
    draw_text(&fb,normal,emoji,"🇸🇪 👨‍💻",8);
    draw_text(&fb,normal,emoji,"👨‍👩‍👧‍👦",9);

    printf("Rendered to /dev/fb0. Press Enter to exit.\n");
    fflush(stdout);
    getchar();

    FT_Done_Face(normal);
    if (emoji) FT_Done_Face(emoji);
    free(normal_path); free(emoji_path);
    FcFini();
    FT_Done_FreeType(ft);
    fb_close(&fb);
    return 0;
}
