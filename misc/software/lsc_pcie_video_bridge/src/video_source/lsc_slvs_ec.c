// SPDX-License-Identifier: GPL-2.0-only
/*
 * Copyright (c) 2026 Lattice Semiconductor Corporation
 */

#include "lsc_slvs_ec.h"

#include "lsc_video_source.h"
#include "sensor/lsc_imx535.h"

#include <linux/delay.h>
#include <linux/i2c.h>
#include <linux/kernel.h>
#include <linux/media-bus-format.h>
#include <linux/moduleparam.h>
#include <linux/property.h>
#include <linux/videodev2.h>
#include <media/v4l2-ctrls.h>
#include <media/v4l2-device.h>
#include <media/v4l2-subdev.h>

static const u32 slvs_ec_allowed_lanes[] = { 1, 2, 4 };
static const u32 slvs_ec_allowed_bit_widths[] = { 8, 10, 12 };
static const u64 slvs_ec_allowed_data_rates[] = { 1188000000ULL, 2376000000ULL, 4752000000ULL };

static bool slvs_ec_u32_is_allowed(u32 value, const u32 *allowed, size_t count)
{
    size_t i;

    for (i = 0; i < count; i++) {
        if (allowed[i] == value)
            return true;
    }
    return false;
}

static bool slvs_ec_u64_is_allowed(u64 value, const u64 *allowed, size_t count)
{
    size_t i;

    for (i = 0; i < count; i++) {
        if (allowed[i] == value)
            return true;
    }
    return false;
}

static int slvs_ec_lanes_set(const char *val, const struct kernel_param *kp)
{
    u32 value;
    int ret;

    ret = kstrtou32(val, 0, &value);
    if (ret)
        return ret;

    if (!slvs_ec_u32_is_allowed(value, slvs_ec_allowed_lanes,
                                ARRAY_SIZE(slvs_ec_allowed_lanes)))
        return -EINVAL;

    *(u32 *)kp->arg = value;
    return 0;
}

static int slvs_ec_bit_width_set(const char *val, const struct kernel_param *kp)
{
    u32 value;
    int ret;

    ret = kstrtou32(val, 0, &value);
    if (ret)
        return ret;

    if (!slvs_ec_u32_is_allowed(value, slvs_ec_allowed_bit_widths,
                                ARRAY_SIZE(slvs_ec_allowed_bit_widths)))
        return -EINVAL;

    *(u32 *)kp->arg = value;
    return 0;
}

static int slvs_ec_data_rate_set(const char *val, const struct kernel_param *kp)
{
    u64 value;
    int ret;

    ret = kstrtou64(val, 0, &value);
    if (ret)
        return ret;

    if (!slvs_ec_u64_is_allowed(value, slvs_ec_allowed_data_rates,
                                ARRAY_SIZE(slvs_ec_allowed_data_rates)))
        return -EINVAL;

    *(u64 *)kp->arg = value;
    return 0;
}

static const struct kernel_param_ops slvs_ec_lanes_ops = {
    .set = slvs_ec_lanes_set,
    .get = param_get_uint,
};

static const struct kernel_param_ops slvs_ec_bit_width_ops = {
    .set = slvs_ec_bit_width_set,
    .get = param_get_uint,
};

static const struct kernel_param_ops slvs_ec_data_rate_ops = {
    .set = slvs_ec_data_rate_set,
    .get = param_get_ullong,
};

static u32 slvs_ec_lanes = 1;
module_param_cb(slvs_ec_lanes, &slvs_ec_lanes_ops, &slvs_ec_lanes, 0444);
MODULE_PARM_DESC(slvs_ec_lanes, "Number of SLVS-EC lanes: 1, 2, or 4 (default: 1)");

static u32 slvs_ec_bit_width = 8;
module_param_cb(slvs_ec_bit_width, &slvs_ec_bit_width_ops, &slvs_ec_bit_width, 0444);
MODULE_PARM_DESC(slvs_ec_bit_width, "Bit width of SLVS-EC: 8, 10, or 12 (default: 8)");

static u64 slvs_ec_data_rate = 1188000000ULL;
module_param_cb(slvs_ec_data_rate, &slvs_ec_data_rate_ops, &slvs_ec_data_rate, 0444);
MODULE_PARM_DESC(slvs_ec_data_rate,
                 "Data rate of SLVS-EC: 1188000000, 2376000000, or 4752000000 (default: 1188000000)");

static int slvs_ec_bit_width_to_mbus_code(u32 bit_width, u32 *code)
{
    switch (bit_width) {
    case 8:
        *code = MEDIA_BUS_FMT_SRGGB8_1X8;
        break;
    case 10:
        *code = MEDIA_BUS_FMT_SRGGB10_1X10;
        break;
    case 12:
        *code = MEDIA_BUS_FMT_SRGGB12_1X12;
        break;
    default:
        return -EINVAL;
    }
    return 0;
}

struct lsc_slvs_ec_priv {
    struct device *dev;
    struct lsc_pcie_i2c *pcie_i2c;
    struct v4l2_subdev *sensor_sd;
    struct i2c_client *sensor_client;
    struct fwnode_handle *sensor_fwnode;
    u32 mbus_code;
};

static const struct lsc_video_format lsc_slvs_ec_video_formats[] = {
    {
        .pixelformat = V4L2_PIX_FMT_BGR24,
        .mbus_code = MEDIA_BUS_FMT_SRGGB8_1X8,
        .name = "24-bit BGR",
        .bpp = 3
    },
    {
        .pixelformat = V4L2_PIX_FMT_BGR24,
        .mbus_code = MEDIA_BUS_FMT_SRGGB10_1X10,
        .name = "24-bit BGR",
        .bpp = 3
    },
    {
        .pixelformat = V4L2_PIX_FMT_BGR24,
        .mbus_code = MEDIA_BUS_FMT_SRGGB12_1X12,
        .name = "24-bit BGR",
        .bpp = 3
    },
};
#define LSC_SLVS_EC_VIDEO_FORMATS_ARRAY_SIZE ARRAY_SIZE(lsc_slvs_ec_video_formats)

static int lsc_slvs_ec_get_source_info(void *priv, struct lsc_video_source_info *info)
{
    info->name = "SLVS-EC - IMX535";
    info->driver_name = "lsc_pcie_video_bridge";
    info->card_name = "Lattice SLVS-EC-PCIe Video Bridge";
    info->version = 0x010000;

    return 0;
}

static const struct lsc_video_format *lsc_slvs_ec_enum_video_format(void *priv, unsigned int index)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    unsigned int count = 0;
    unsigned int i;

    for (i = 0; i < LSC_SLVS_EC_VIDEO_FORMATS_ARRAY_SIZE; i++) {
        if (lsc_slvs_ec_video_formats[i].mbus_code != slvs_ec_priv->mbus_code)
            continue;
        if (count == index)
            return &lsc_slvs_ec_video_formats[i];
        count++;
    }
    return NULL;
}

static const struct lsc_video_format *lsc_slvs_ec_find_format(void *priv, u32 pixelformat)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    unsigned int i;

    for (i = 0; i < LSC_SLVS_EC_VIDEO_FORMATS_ARRAY_SIZE; i++) {
        if (lsc_slvs_ec_video_formats[i].pixelformat == pixelformat &&
            lsc_slvs_ec_video_formats[i].mbus_code == slvs_ec_priv->mbus_code) {
            return &lsc_slvs_ec_video_formats[i];
        }
    }
    return NULL;
}

static int lsc_slvs_ec_try_resolution(void *priv, u32 *width, u32 *height)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    struct v4l2_subdev_format sd_fmt = {
        .which = V4L2_SUBDEV_FORMAT_TRY,
        .pad = 0,
        .format = {
            .width = *width,
            .height = *height,
            .code = slvs_ec_priv->mbus_code,
            .field = V4L2_FIELD_NONE,
        },
    };
    int ret;

    ret = v4l2_subdev_call_state_try(slvs_ec_priv->sensor_sd, pad, set_fmt, &sd_fmt);
    if (ret) {
        dev_err(slvs_ec_priv->dev, "Subdev set_fmt failed: %d\n", ret);
        return ret;
    }

    *width = sd_fmt.format.width;
    *height = sd_fmt.format.height;

    return 0;
}

static int lsc_slvs_ec_set_resolution(void *priv, u32 *width, u32 *height)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    struct v4l2_subdev_format sd_fmt = {
        .which = V4L2_SUBDEV_FORMAT_ACTIVE,
        .pad = 0,
        .format = {
            .width = *width,
            .height = *height,
            .code = slvs_ec_priv->mbus_code,
            .field = V4L2_FIELD_NONE,
        },
    };
    int ret;

    ret = v4l2_subdev_call_state_active(slvs_ec_priv->sensor_sd, pad, set_fmt, &sd_fmt);
    if (ret) {
        dev_err(slvs_ec_priv->dev, "Subdev set_fmt failed: %d\n", ret);
        return ret;
    }

    *width = sd_fmt.format.width;
    *height = sd_fmt.format.height;

    return 0;
}

static int lsc_slvs_ec_enum_frame_size(void *priv, u32 index, struct lsc_video_frame_size *frame_size)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
	struct v4l2_subdev_frame_size_enum fse = {
		.index = index,
		.code = slvs_ec_priv->mbus_code,
		.which = V4L2_SUBDEV_FORMAT_ACTIVE,
	};
    int ret;

	ret = v4l2_subdev_call(slvs_ec_priv->sensor_sd, pad, enum_frame_size, NULL, &fse);
	if (ret)
		return ret;

    frame_size->width = fse.max_width;
    frame_size->height = fse.max_height;

	return 0;
}

static int lsc_slvs_ec_enum_frame_interval(void *priv, u32 index, struct lsc_video_frame_interval *frame_interval)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    struct v4l2_subdev_frame_interval_enum fie = {
        .index = index,
        .code = slvs_ec_priv->mbus_code,
		.width = frame_interval->frame_size.width,
		.height = frame_interval->frame_size.height,
        .which = V4L2_SUBDEV_FORMAT_ACTIVE,
    };
    int ret;

    ret = v4l2_subdev_call(slvs_ec_priv->sensor_sd, pad, enum_frame_interval, NULL, &fie);
    if (ret)
        return ret;

    frame_interval->numerator = fie.interval.numerator;
    frame_interval->denominator = fie.interval.denominator;

    return 0;
}

static int lsc_slvs_ec_get_frame_interval(void *priv, struct lsc_video_frame_interval *frame_interval)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    struct v4l2_subdev_frame_interval fi = { .pad = 0 };
    int ret;

    ret = v4l2_subdev_call_state_active(slvs_ec_priv->sensor_sd, pad, get_frame_interval, &fi);
    if (ret)
        return ret;

    frame_interval->numerator = fi.interval.numerator;
    frame_interval->denominator = fi.interval.denominator;

    return 0;
}

static int lsc_slvs_ec_set_frame_interval(void *priv, struct lsc_video_frame_interval *frame_interval)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    struct v4l2_subdev_frame_interval fi = {
        .pad = 0,
        .interval = {
            .numerator = frame_interval->numerator,
            .denominator = frame_interval->denominator,
        },
    };
    int ret;

    ret = v4l2_subdev_call_state_active(slvs_ec_priv->sensor_sd, pad, set_frame_interval, &fi);
    if (ret)
        return ret;

    frame_interval->numerator = fi.interval.numerator;
    frame_interval->denominator = fi.interval.denominator;

    return 0;
}

static int lsc_slvs_ec_start_stream(void *priv)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;
    int ret;

    ret = v4l2_subdev_call(slvs_ec_priv->sensor_sd, video, s_stream, 1);
    if (ret < 0 && ret != -ENOIOCTLCMD) {
        dev_err(slvs_ec_priv->dev, "Failed to start sensor stream: %d\n", ret);
        return ret;
    }

    return 0;
}

static int lsc_slvs_ec_stop_stream(void *priv)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv = priv;

    return v4l2_subdev_call(slvs_ec_priv->sensor_sd, video, s_stream, 0);
}

static const struct lsc_video_source_ops lsc_slvs_ec_video_source_ops = {
    .get_source_info = lsc_slvs_ec_get_source_info,
    .enum_video_format = lsc_slvs_ec_enum_video_format,
    .find_format = lsc_slvs_ec_find_format,
    .try_resolution = lsc_slvs_ec_try_resolution,
    .set_resolution = lsc_slvs_ec_set_resolution,
    .enum_frame_size = lsc_slvs_ec_enum_frame_size,
    .enum_frame_interval = lsc_slvs_ec_enum_frame_interval,
    .get_frame_interval = lsc_slvs_ec_get_frame_interval,
    .set_frame_interval = lsc_slvs_ec_set_frame_interval,
    .start_stream = lsc_slvs_ec_start_stream,
    .stop_stream = lsc_slvs_ec_stop_stream,
};

static int lsc_slvs_ec_add_v4l2_subdev(
    struct lsc_slvs_ec_priv *slvs_ec_priv,
    struct v4l2_device *v4l2_dev,
    struct v4l2_ctrl_handler *ctrl_handler)
{
    struct device *dev = slvs_ec_priv->dev;
    struct property_entry imx535_props[] = {
        PROPERTY_ENTRY_U32("clock-frequency", 74250000),
        PROPERTY_ENTRY_U32("num-lanes", slvs_ec_lanes),
        PROPERTY_ENTRY_U32("bit-width", slvs_ec_bit_width),
        PROPERTY_ENTRY_U64("data-rate", slvs_ec_data_rate),
        { }
    };
    struct fwnode_handle *fwnode;
    const struct software_node *swnode;
    struct i2c_board_info info = {
        I2C_BOARD_INFO("lsc-imx535", 0x36),
    };
    struct i2c_adapter *adapter;
    struct i2c_client *client;
    struct v4l2_subdev *sd;
    int ret;

    adapter = &slvs_ec_priv->pcie_i2c->adapter;
    if (!adapter) {
        dev_err(dev, "I2C adapter not found\n");
        return -EINVAL;
    }

    fwnode = fwnode_create_software_node(imx535_props, NULL);
    if (IS_ERR(fwnode)) {
        dev_err(dev,
                "Failed to create sensor fwnode: %ld\n", PTR_ERR(fwnode));
        return PTR_ERR(fwnode);
    }

    swnode = to_software_node(fwnode);
    info.swnode = swnode;

    client = i2c_new_client_device(adapter, &info);
    if (IS_ERR(client)) {
        dev_err(dev,
                "Failed to create i2c client: %ld\n", PTR_ERR(client));
        fwnode_remove_software_node(fwnode);
        return PTR_ERR(client);
    }

    sd = i2c_get_clientdata(client);
    if (!sd) {
        dev_err(dev, "No subdev from i2c client\n");
        i2c_unregister_device(client);
        fwnode_remove_software_node(fwnode);
        return -ENODEV;
    }

    ret = v4l2_device_register_subdev(v4l2_dev, sd);
    if (ret) {
        dev_err(dev,
                "Failed to register subdev: %d\n", ret);
        i2c_unregister_device(client);
        fwnode_remove_software_node(fwnode);
        return ret;
    }

    dev_info(dev, "Registered imx535 subdev to V4L2 device\n");
    slvs_ec_priv->sensor_sd = sd;
    slvs_ec_priv->sensor_client = client;
    slvs_ec_priv->sensor_fwnode = fwnode;

    if (sd->ctrl_handler) {
        int ret = v4l2_ctrl_add_handler(ctrl_handler, sd->ctrl_handler, NULL, true);
        if (ret) {
            dev_warn(dev, "Failed to add sensor ctrl handler: %d\n", ret);
            v4l2_device_unregister_subdev(sd);
            i2c_unregister_device(client);
            fwnode_remove_software_node(fwnode);
            slvs_ec_priv->sensor_sd = NULL;
            slvs_ec_priv->sensor_client = NULL;
            slvs_ec_priv->sensor_fwnode = NULL;
            return ret;
        }
    }

	return 0;
}

int lsc_slvs_ec_init(
    struct lsc_pcie_i2c *pcie_i2c,
    struct v4l2_device *v4l2_dev,
    struct v4l2_ctrl_handler *ctrl_handler,
    struct lsc_video_source **video_src_out)
{
    struct device *dev = pcie_i2c->adapter.dev.parent;
    struct lsc_video_source *video_src;
    struct lsc_slvs_ec_priv *slvs_ec_priv;
    int ret;

    slvs_ec_priv = kzalloc(sizeof(*slvs_ec_priv), GFP_KERNEL);
    if (!slvs_ec_priv) {
        dev_err(dev, "Failed to allocate memory for SLVS-EC private data\n");
        return -ENOMEM;
    }

    slvs_ec_priv->pcie_i2c = pcie_i2c;
    slvs_ec_priv->dev = dev;

    ret = slvs_ec_bit_width_to_mbus_code(slvs_ec_bit_width, &slvs_ec_priv->mbus_code);
    if (ret) {
        dev_err(dev, "Unsupported bit width %u\n", slvs_ec_bit_width);
        kfree(slvs_ec_priv);
        return ret;
    }

    ret = lsc_slvs_ec_add_v4l2_subdev(slvs_ec_priv, v4l2_dev, ctrl_handler);
    if (ret) {
        dev_err(dev, "Failed to add v4l2 subdev\n");
        kfree(slvs_ec_priv);
        return ret;
    }

    video_src = kzalloc(sizeof(*video_src), GFP_KERNEL);
    if (!video_src) {
        dev_err(dev, "Failed to allocate video source\n");
        if (slvs_ec_priv->sensor_sd) {
            v4l2_device_unregister_subdev(slvs_ec_priv->sensor_sd);
        }
        if (slvs_ec_priv->sensor_client) {
            i2c_unregister_device(slvs_ec_priv->sensor_client);
        }
        if (slvs_ec_priv->sensor_fwnode) {
            fwnode_remove_software_node(slvs_ec_priv->sensor_fwnode);
        }
        kfree(slvs_ec_priv);
        return -ENOMEM;
    }

    video_src->ops = &lsc_slvs_ec_video_source_ops;
    video_src->priv = slvs_ec_priv;

    *video_src_out = video_src;
    dev_info(dev, "SLVS-EC initialized successfully\n");

    return 0;
}

void lsc_slvs_ec_cleanup(struct lsc_video_source *video_src)
{
    struct lsc_slvs_ec_priv *slvs_ec_priv;

    if (!video_src)
        return;

    slvs_ec_priv = video_src->priv;

    if (slvs_ec_priv) {
        if (slvs_ec_priv->sensor_sd) {
            v4l2_device_unregister_subdev(slvs_ec_priv->sensor_sd);
            slvs_ec_priv->sensor_sd = NULL;
        }
        if (slvs_ec_priv->sensor_client) {
            i2c_unregister_device(slvs_ec_priv->sensor_client);
            slvs_ec_priv->sensor_client = NULL;
        }
        if (slvs_ec_priv->sensor_fwnode) {
            fwnode_remove_software_node(slvs_ec_priv->sensor_fwnode);
            slvs_ec_priv->sensor_fwnode = NULL;
        }
        dev_info(slvs_ec_priv->dev, "SLVS-EC cleaned up successfully\n");
        kfree(slvs_ec_priv);
    }

    kfree(video_src);
}