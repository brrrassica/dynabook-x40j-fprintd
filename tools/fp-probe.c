/*
 * fp-probe - read-only probe for the Dynabook X40-J fingerprint sensor
 *            (Synaptics UWP WBDI, 06cb:00d4)
 *
 * It performs only two operations:
 *   1. vendor control request 0x14: read the sensor TLS session status
 *      (same request synaTudorMiS calls REQUEST_TLS_SESSION_STATUS);
 *   2. if the sensor is NOT in a TLS session, send VCSFW_CMD_GET_VERSION
 *      (0x01) over bulk OUT and print the bulk IN reply.
 *
 * GET_VERSION is a read-only command. Nothing is written to the sensor and
 * no pairing, reset or bootloader command is ever sent. If the TLS status
 * cannot be read, or reports an established session, the tool stops without
 * sending anything on the bulk endpoints.
 *
 * Build: make -C tools
 * Run:   sudo ./tools/fp-probe
 */

#include <errno.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <libusb-1.0/libusb.h>

#define VID 0x06cb
#define PID 0x00d4

#define EP_OUT 0x01 /* bulk OUT, commands */
#define EP_IN 0x81  /* bulk IN, replies */

#define REQUEST_TLS_SESSION_STATUS 0x14
#define CMD_GET_VERSION 0x01

static void hexdump(const uint8_t *buf, int len)
{
   for (int i = 0; i < len; i++)
   {
      printf("%02x ", buf[i]);
      if ((i + 1) % 16 == 0)
         printf("\n");
   }
   if (len % 16 != 0)
      printf("\n");
}

static uint32_t rd_u32(const uint8_t *p)
{
   return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 |
          (uint32_t)p[3] << 24;
}

static uint16_t rd_u16(const uint8_t *p)
{
   return (uint16_t)(p[0] | p[1] << 8);
}

/* Field order follows synaTudorMiS parse_get_version() (38-byte reply). */
static void parse_get_version(const uint8_t *r, int len)
{
   if (len < 38)
   {
      printf("Reply is shorter than 38 bytes; not parsing.\n");
      return;
   }

   printf("  status         : 0x%04x\n", rd_u16(r));
   printf("  build time     : %" PRIu32 "\n", rd_u32(r + 2));
   printf("  build number   : %" PRIu32 "\n", rd_u32(r + 6));
   printf("  firmware       : %u.%u\n", r[10], r[11]);
   printf("  target         : %u\n", r[12]);
   printf("  product id     : 0x%02x (%c)\n", r[13],
          r[13] >= 32 && r[13] < 127 ? r[13] : '.');
   printf("  silicon rev    : %u\n", r[14]);
   printf("  formal release : %u\n", r[15]);
   printf("  platform       : %u\n", r[16]);
   printf("  patch          : %u\n", r[17]);
   printf("  serial number  : ");
   for (int i = 0; i < 6; i++)
      printf("%02x", r[18 + i]);
   printf("\n");
   printf("  security       : 0x%04x\n", rd_u16(r + 24));
   printf("  interface      : 0x%02x\n", r[26]);
   printf("  device type    : 0x%02x\n", r[34]);
   printf("  provision state: %u\n", r[37] & 0x0f);
}

int main(void)
{
   libusb_context *ctx = NULL;
   libusb_device_handle *dev = NULL;
   int rc, got;
   int ret = EXIT_FAILURE;
   uint8_t tls[2] = {0, 0};
   uint8_t resp[64];

   rc = libusb_init(&ctx);
   if (rc < 0)
   {
      fprintf(stderr, "libusb_init: %s\n", libusb_error_name(rc));
      return EXIT_FAILURE;
   }

   dev = libusb_open_device_with_vid_pid(ctx, VID, PID);
   if (!dev)
   {
      fprintf(stderr, "Device %04x:%04x not found.\n", VID, PID);
      goto out_ctx;
   }

   /* No kernel driver is bound on this device, but be polite anyway. */
   if (libusb_kernel_driver_active(dev, 0) == 1)
      libusb_detach_kernel_driver(dev, 0);

   rc = libusb_claim_interface(dev, 0);
   if (rc < 0)
   {
      fprintf(stderr, "claim interface 0: %s\n", libusb_error_name(rc));
      goto out_dev;
   }

   /* 1. Read-only TLS session status. */
   rc = libusb_control_transfer(dev, 0xC0, REQUEST_TLS_SESSION_STATUS, 0, 0,
                               tls, sizeof(tls), 1000);
   if (rc < 0)
   {
      fprintf(stderr,
              "TLS status request failed: %s (%d). Not sending anything.\n",
              libusb_error_name(rc), rc);
      goto out_release;
   }
   printf("TLS status reply (%d bytes): %02x %02x -> sensor %s\n", rc, tls[0],
          tls[1],
          tls[0] ? "IS in a TLS session" : "is NOT in a TLS session");

   if (tls[0] != 0)
   {
      fprintf(stderr,
              "Refusing to send GET_VERSION while the sensor is in a TLS "
              "session.\n");
      goto out_release;
   }

   /* 2. GET_VERSION: read-only. */
   {
      uint8_t cmd = CMD_GET_VERSION;
      int sent = 0;
      rc = libusb_bulk_transfer(dev, EP_OUT, &cmd, 1, &sent, 2000);
      if (rc < 0 || sent != 1)
      {
         fprintf(stderr, "GET_VERSION send failed: %s (%d), sent %d\n",
                 libusb_error_name(rc), rc, sent);
         goto out_release;
      }
   }

   memset(resp, 0, sizeof(resp));
   got = 0;
   rc = libusb_bulk_transfer(dev, EP_IN, resp, sizeof(resp), &got, 2000);
   if (rc < 0)
   {
      fprintf(stderr, "GET_VERSION receive failed: %s (%d)\n",
              libusb_error_name(rc), rc);
      goto out_release;
   }

   printf("GET_VERSION reply (%d bytes):\n", got);
   hexdump(resp, got);
   parse_get_version(resp, got);
   ret = EXIT_SUCCESS;

out_release:
   libusb_release_interface(dev, 0);
out_dev:
   libusb_close(dev);
out_ctx:
   libusb_exit(ctx);
   return ret;
}
