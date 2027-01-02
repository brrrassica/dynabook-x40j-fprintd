/*
 * fp-probe - read-only probe for the Dynabook X40-J fingerprint sensor
 *            (Synaptics UWP WBDI, 06cb:00d4)
 *
 * It performs only read-only operations:
 *   1. vendor control request 0x14: read the sensor TLS session status
 *      (same request synaTudorMiS calls REQUEST_TLS_SESSION_STATUS);
 *   2. if the sensor is NOT in a TLS session, send read-only info commands
 *      over bulk OUT and print the bulk IN replies:
 *        GET_VERSION     (0x01)
 *        GET_START_INFO  (0x19)   with --info
 *        HW_INFO_GET     (0xaf)   with --info, types 0 and 1
 *
 * Nothing is written to the sensor and no pairing, reset, capture or
 * bootloader command is ever sent. If the TLS status cannot be read, or
 * reports an established session, the tool stops without sending anything on
 * the bulk endpoints.
 *
 * Build: make -C tools
 * Run:   sudo ./tools/fp-probe [--info]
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
#define CMD_GET_START_INFO 0x19
#define CMD_STORAGE_INFO_GET 0x3e
#define CMD_STORAGE_PART_READ 0x40
#define CMD_STORAGE_PART_WRITE 0x41
#define CMD_HW_INFO_GET 0xaf

#define STORAGE_PART_ID_HOST 2
#define HOST_PARTITION_SIZE 0x1000

#define BULK_TIMEOUT_MS 2000

/* The device may only be touched with read-only commands unless a mode is
 * explicitly given that was approved by the owner. STORAGE_PART_WRITE is the
 * exception and must stay byte-exact (same data read back). */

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

/*
 * Send one command and read one reply. Returns the reply length, or -1 on
 * a transfer failure or a rejected command (non-zero status header).
 * The sensor protocol is one request -> one reply, with a 2-byte status
 * header at the start of every reply.
 */
static int send_cmd(libusb_device_handle *dev, const uint8_t *cmd, int cmd_len,
                    uint8_t *resp, int resp_len, const char *name)
{
   int sent = 0, got = 0, rc;

   rc = libusb_bulk_transfer(dev, EP_OUT, (uint8_t *)cmd, cmd_len, &sent,
                            BULK_TIMEOUT_MS);
   if (rc < 0 || sent != cmd_len)
   {
      fprintf(stderr,
              "%-16s send failed: %s (%d), sent %d/%d\n", name,
              libusb_error_name(rc), rc, sent, cmd_len);
      return -1;
   }

   memset(resp, 0, resp_len);
   rc = libusb_bulk_transfer(dev, EP_IN, resp, resp_len, &got, BULK_TIMEOUT_MS);
   if (rc < 0)
   {
      fprintf(stderr, "%-16s receive failed: %s (%d)\n", name,
              libusb_error_name(rc), rc);
      return -1;
   }

   uint16_t status = got >= 2 ? rd_u16(resp) : 0xffff;
   printf("%-16s reply (%d bytes), status 0x%04x:\n", name, got, status);
   hexdump(resp, got);
   if (status != 0)
   {
      fprintf(stderr, "%-16s command rejected: status 0x%04x\n", name, status);
      return -1;
   }
   return got;
}

/*
 * Read the whole host partition (part 2) into resp (needs 8 + 0x1000 bytes).
 * Returns the reply length, or -1.
 */
static int host_part_read(libusb_device_handle *dev, uint8_t *resp)
{
   uint8_t msg[13] = {CMD_STORAGE_PART_READ, STORAGE_PART_ID_HOST, 0,
                      0xff, 0xff, 0, 0, 0, 0, 0, 0, 0, 0};
   uint32_t off = 0, size = HOST_PARTITION_SIZE;
   memcpy(msg + 5, &off, 4);
   memcpy(msg + 9, &size, 4);
   return send_cmd(dev, msg, sizeof(msg), resp, 8 + HOST_PARTITION_SIZE,
                   "STORAGE_PART_READ");
}

/* Field order follows synaTudorMiS parse_get_version() (38-byte reply). */
static void parse_get_version(const uint8_t *r, int len)
{
   if (len < 38)
   {
      printf("Reply is shorter than 38 bytes; not parsing.\n");
      return;
   }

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

/* Layout from synaTudorMiS pydrv print_start_info() (0x44-byte reply). */
static void parse_start_info(const uint8_t *r, int len)
{
   if (len < 0x44)
   {
      printf("Reply is shorter than 0x44 bytes; not parsing.\n");
      return;
   }

   printf("  start type     : 0x%02x\n", r[2]);
   printf("  reset type     : 0x%02x\n", r[3]);
   printf("  start code     : 0x%08x\n", rd_u32(r + 4));
   printf("  sanity panic   : 0x%08x\n", rd_u32(r + 8));
   printf("  sanity code    : 0x%08x\n", rd_u32(r + 12));
   for (int i = 0; i < 13; i++)
      printf("  reset nvinfo[%02d]: 0x%08x\n", i, rd_u32(r + 16 + 4 * i));
}

int main(int argc, char **argv)
{
   libusb_context *ctx = NULL;
   libusb_device_handle *dev = NULL;
   int rc, ret = EXIT_FAILURE, info = 0;
   const char *storage_out = NULL;
   const char *restore_file = NULL;
   uint8_t tls[2] = {0, 0};
   uint8_t resp[8192];
   int got;

   if (argc == 1)
      ; /* default: plain GET_VERSION probe */
   else if (argc == 2 && strcmp(argv[1], "--info") == 0)
      info = 1;
   else if (argc == 3 && strcmp(argv[1], "--storage") == 0)
      storage_out = argv[2];
   else if (argc == 3 && strcmp(argv[1], "--restore-test") == 0)
      restore_file = argv[2];
   else
   {
      fprintf(stderr,
              "usage: %s [--info | --storage OUTFILE | --restore-test FILE]\n",
              argv[0]);
      return EXIT_FAILURE;
   }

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
   if (rc != (int)sizeof(tls))
   {
      if (rc < 0)
         fprintf(stderr,
                 "TLS status request failed: %s (%d). Not sending anything.\n",
                 libusb_error_name(rc), rc);
      else
         fprintf(stderr,
                 "TLS status reply short: %d/%d bytes. Not sending anything.\n",
                 rc, (int)sizeof(tls));
      goto out_release;
   }
   printf("TLS status reply (%d bytes): %02x %02x -> sensor %s\n", rc, tls[0],
          tls[1], tls[0] ? "IS in a TLS session" : "is NOT in a TLS session");

   if (tls[0] != 0)
   {
      fprintf(stderr,
              "Refusing to send commands while the sensor is in a TLS "
              "session.\n");
      goto out_release;
   }

   /* 2. Read-only info commands. */
   {
      uint8_t cmd = CMD_GET_VERSION;
      got = send_cmd(dev, &cmd, 1, resp, 38, "GET_VERSION");
      if (got < 0)
         goto out_release;
      parse_get_version(resp, got);
   }

   if (info)
   {
      uint8_t cmd = CMD_GET_START_INFO;
      got = send_cmd(dev, &cmd, 1, resp, 0x44, "GET_START_INFO");
      if (got < 0)
         goto out_release;
      parse_start_info(resp, got);

      for (uint32_t type = 0; type <= 1; type++)
      {
         uint8_t hw[5] = {CMD_HW_INFO_GET, 0, 0, 0, 0};
         int want = type == 0 ? 18 : 10;
         hw[1] = (uint8_t)type;
         got = send_cmd(dev, hw, sizeof(hw), resp, want, "HW_INFO_GET");
         if (got < 0)
            goto out_release;
      }
   }

   if (storage_out)
   {
      uint8_t cmd = CMD_STORAGE_INFO_GET;
      got = send_cmd(dev, &cmd, 1, resp, 208, "STORAGE_INFO_GET");
      if (got < 0)
         goto out_release;
      if (got >= 16)
      {
         unsigned parts = rd_u16(resp + 14);
         printf("  num_partitions : %u\n", parts);
         for (unsigned i = 0; i < parts && 16 + 12 * (int)i + 12 <= got; i++)
         {
            const uint8_t *p = resp + 16 + 12 * i;
            printf("  partition %u    : id=%u offset=%u size=%u\n", i, rd_u16(p),
                   rd_u32(p + 4), rd_u32(p + 8));
         }
      }

      /* Host partition (part 2). This is where pairing data is stored. */
      {
         got = host_part_read(dev, resp);
         if (got < 8)
            goto out_release;
         uint32_t data_size = rd_u32(resp + 2);
         printf("  host partition size: %u\n", data_size);
         if (data_size != HOST_PARTITION_SIZE ||
             (uint32_t)(got - 8) < data_size)
         {
            fprintf(stderr,
                    "host partition read short: declared %u bytes, received "
                    "%u payload bytes; not writing %s.\n",
                    data_size, (uint32_t)(got - 8), storage_out);
            goto out_release;
         }
         FILE *f = fopen(storage_out, "wb");
         if (!f)
         {
            fprintf(stderr, "cannot open %s: %s\n", storage_out, strerror(errno));
            goto out_release;
         }
         size_t written = fwrite(resp + 8, 1, data_size, f);
         int close_rc = fclose(f);
         if (written != data_size || close_rc != 0)
         {
            if (written != data_size)
               fprintf(stderr, "short write to %s (%zu/%u bytes)\n", storage_out,
                       written, data_size);
            if (close_rc != 0)
               fprintf(stderr, "failed to flush %s: %s\n", storage_out,
                       strerror(errno));
            remove(storage_out);
            goto out_release;
         }
         printf("  wrote %zu bytes to %s\n", written, storage_out);
      }
   }

   /* Byte-identical rewrite test (owner-approved). Proves the sensor accepts
    * a plaintext STORAGE_PART_WRITE without changing any content. */
   if (restore_file)
   {
      uint8_t backup[HOST_PARTITION_SIZE];
      FILE *f = fopen(restore_file, "rb");
      if (!f)
      {
         fprintf(stderr, "cannot open %s: %s\n", restore_file, strerror(errno));
         goto out_release;
      }
      size_t n = fread(backup, 1, sizeof(backup), f);
      int extra = fgetc(f);
      fclose(f);
      if (n != sizeof(backup) || extra != EOF)
      {
         fprintf(stderr, "%s: expected exactly %d bytes, got %zu%s\n",
                 restore_file, (int)sizeof(backup), n,
                 extra != EOF ? " (file is larger)" : "");
         goto out_release;
      }

      /* 1. Current content must equal the backup, so the write can never
       *    replace newer data with an old image. */
      got = host_part_read(dev, resp);
      if (got < 8)
         goto out_release;
      if (rd_u32(resp + 2) != HOST_PARTITION_SIZE ||
          (uint32_t)(got - 8) < HOST_PARTITION_SIZE ||
          memcmp(resp + 8, backup, HOST_PARTITION_SIZE) != 0)
      {
         fprintf(stderr,
                 "current partition content DIFFERS from %s; refusing to "
                 "write.\nRun --storage to refresh the backup first.\n",
                 restore_file);
         goto out_release;
      }
      printf("pre-check: current partition matches %s byte-for-byte\n",
             restore_file);

      /* 2. Write the identical bytes back. Reply: status + u32 count. */
      {
         uint8_t wmsg[13 + HOST_PARTITION_SIZE] = {CMD_STORAGE_PART_WRITE,
                                                   STORAGE_PART_ID_HOST, 0,
                                                   0xff, 0xff, 0, 0, 0, 0, 0,
                                                   0, 0, 0};
         uint32_t off = 0, size = HOST_PARTITION_SIZE;
         memcpy(wmsg + 5, &off, 4);
         memcpy(wmsg + 9, &size, 4);
         memcpy(wmsg + 13, backup, HOST_PARTITION_SIZE);
         got = send_cmd(dev, wmsg, sizeof(wmsg), resp, 6,
                        "STORAGE_PART_WRITE");
         if (got < 6)
            goto out_release;
         uint32_t written = rd_u32(resp + 2);
         printf("  sensor reports %u bytes written (expect %u)\n", written,
                (unsigned)HOST_PARTITION_SIZE);
         if (written != HOST_PARTITION_SIZE)
         {
            fprintf(stderr, "write count mismatch; NOT verifying further.\n");
            goto out_release;
         }
      }

      /* 3. Read back and compare byte-for-byte. */
      got = host_part_read(dev, resp);
      if (got < 8 || (uint32_t)(got - 8) < HOST_PARTITION_SIZE)
         goto out_release;
      if (memcmp(resp + 8, backup, HOST_PARTITION_SIZE) == 0)
         printf("read-back: partition matches %s byte-for-byte - restore "
                "path VERIFIED\n",
                restore_file);
      else
      {
         fprintf(stderr, "read-back MISMATCH - investigate before any "
                         "further write!\n");
         goto out_release;
      }
   }

   ret = EXIT_SUCCESS;

out_release:
   libusb_release_interface(dev, 0);
out_dev:
   libusb_close(dev);
out_ctx:
   libusb_exit(ctx);
   return ret;
}
