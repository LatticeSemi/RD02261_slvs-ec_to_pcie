// SPDX-License-Identifier: GPL-2.0
// Copyright (C) 2026 Lattice Semiconductor Corporation
// Copyright (C) 2018 Intel Corporation

#include "lsc_imx535.h"

#include <linux/bitfield.h>
#include <linux/clk.h>
#include <linux/i2c.h>
#include <linux/version.h>
#include <linux/module.h>
#if LINUX_VERSION_CODE >= KERNEL_VERSION(6, 12, 0)
#include <linux/unaligned.h>
#else
#include <asm/unaligned.h>
#endif
#include <media/v4l2-ctrls.h>
#include <media/v4l2-device.h>
#include <media/v4l2-fwnode.h>

#include <linux/delay.h>
#include <linux/math64.h>

#define IMX535_REG_VALUE_08BIT		1
#define IMX535_REG_VALUE_16BIT		2
#define IMX535_REG_VALUE_24BIT		3

#define IMX535_REG16(addr, val) \
	{ (addr),     (val) & 0xFF }, \
	{ (addr) + 1, ((val) >> 8) & 0xFF }

#define IMX535_REG24(addr, val) \
	{ (addr),     (val) & 0xFF }, \
	{ (addr) + 1, ((val) >> 8) & 0xFF }, \
	{ (addr) + 2, ((val) >> 16) & 0xFF }

#define IMX535_MAX_RESOLUTION_WIDTH 4128
#define IMX535_MAX_RESOLUTION_HEIGHT 3008

#define IMX535_REG_STANDBY  0x3000
enum imx535_standby_mode {
	IMX535_NORMAL_OP = 0,
	IMX535_STANDBY_OP = 1,
};

#define IMX535_REG_XMSTA    0x3010
enum imx535_xmsta {
	IMX535_MASTER_START = 0,
	IMX535_MASTER_STOP = 1,
};

#define IMX535_REG_INCKSEL_ST0 0x3014
#define IMX535_REG_INCKSEL_ST1 0x3015
#define IMX535_REG_INCKSEL_ST2 0x3016
#define IMX535_REG_INCKSEL_ST3 0x3018
#define IMX535_REG_INCKSEL_ST4 0x3019
#define IMX535_REG_INCKSEL_ST5 0x301B

#define IMX535_REG_HVMODE         0x303C
enum imx535_hvmode {
	IMX535_HV_ALL_PIXEL = 0,
	IMX535_HV_1_2_SUBSAMPLING = 1,
};

#define IMX535_REG_VOPB_VBLK_HWIDTH 0x30D0
#define IMX535_REG_FINFO_HWIDTH     0x30D2

#define IMX535_REG_VMAX             0x30D4

#define IMX535_REG_HMAX             0x30D8

#define IMX535_REG_FREQ  0x30DC
enum imx535_slvs_ec_freq {
	IMX535_SLVS_EC_FREQ_4_752_Gbps = 0,
	IMX535_SLVS_EC_FREQ_2_376_Gbps = 1,
	IMX535_SLVS_EC_FREQ_1_188_Gbps = 2,
};
#define IMX535_SLVS_EC_FREQ_COUNT 3

enum imx535_bit_width {
	IMX535_BIT_WIDTH_10BIT = 0,
	IMX535_BIT_WIDTH_12BIT = 1,
	IMX535_BIT_WIDTH_8BIT = 2,
};
#define IMX535_BIT_WIDTH_COUNT 3

#define IMX535_REG_GMRWT 0x30E2
#define IMX535_REG_GMTWT 0x30E3
#define IMX535_REG_GSDLY 0x30E6

#define IMX535_REG_ROI_MODE  0x3100
enum imx535_roi_mode {
	IMX535_ROI_MODE = 0,
	IMX535_OVERLAP_ROI_MODE = 1,
};

#define IMX535_REG_FID0_ROI_EN  0x3104
#define IMX535_REG_FID0_ROIPH1  0x3120
#define IMX535_REG_FID0_ROIPV1  0x3122
#define IMX535_REG_FID0_ROIWH1  0x3124
#define IMX535_REG_FID0_ROIWV1  0x3126

#define IMX535_REG_FID0_ROIPH2  (IMX535_REG_FID0_ROIPH1 + 8)
#define IMX535_REG_FID0_ROIPV2  (IMX535_REG_FID0_ROIPV1 + 8)
#define IMX535_REG_FID0_ROIWH2  (IMX535_REG_FID0_ROIWH1 + 8)
#define IMX535_REG_FID0_ROIWV2  (IMX535_REG_FID0_ROIWV1 + 8)

#define IMX535_REG_FID0_ROIPH3  (IMX535_REG_FID0_ROIPH1 + 16)
#define IMX535_REG_FID0_ROIPV3  (IMX535_REG_FID0_ROIPV1 + 16)
#define IMX535_REG_FID0_ROIWH3  (IMX535_REG_FID0_ROIWH1 + 16)
#define IMX535_REG_FID0_ROIWV3  (IMX535_REG_FID0_ROIWV1 + 16)

#define IMX535_FID0_ROI_EN_DEFAULT 0x03
#define IMX535_FID0_ROI_ALIGNMENT 16
#define IMX535_ROI_BLANKING 100

#define IMX535_REG_ADBIT   0x3200
#define IMX535_ADBIT_BASE  0x04
#define IMX535_ADBIT_MASK  GENMASK(5, 4)

#define IMX535_REG_HV_DIRECTION    0x3204
enum imx535_hv_direction {
	IMX535_NORMAL = 0,
	IMX535_INVERTED = 1,
};

#define IMX535_REG_INCKSEL_N0 0x321C
#define IMX535_REG_INCKSEL_N1 0x321D
#define IMX535_REG_INCKSEL_N2 0x321E
#define IMX535_REG_INCKSEL_N3 0x321F

#define IMX535_REG_INCKSEL_S0 0x3220
#define IMX535_REG_INCKSEL_S1 0x3221
#define IMX535_REG_INCKSEL_S2 0x3222
#define IMX535_REG_INCKSEL_S3 0x3223

#define IMX535_REG_INCKSEL_D0 0x3224
#define IMX535_REG_INCKSEL_D1 0x3225
#define IMX535_REG_INCKSEL_D2 0x3226
#define IMX535_REG_INCKSEL_D3 0x3227

#define IMX535_REG_SLVS_TYPE    0x322B
enum imx535_slvs_type {
	IMX535_SLVS_EC = 2,
	IMX535_SLVS = 6,
};

#define IMX535_REG_3233 0x3233
static const u8 imx535_3233_vals[IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_SLVS_EC_FREQ_4_752_Gbps] = 0x00,
	[IMX535_SLVS_EC_FREQ_2_376_Gbps] = 0x50,
	[IMX535_SLVS_EC_FREQ_1_188_Gbps] = 0xA0,
};

#define IMX535_REG_LLBLANK    0x323C
#define IMX535_REG_LLBLANK_DEFAULT 0x31

#define IMX535_REG_VINT_EN    0x323E
#define IMX535_REG_VINT_EN_DEFAULT 0x5B

#define IMX535_REG_ODBIT     0x3430
#define IMX535_ODBIT_MASK    GENMASK(1, 0)

#define IMX535_REG_GAIN_RTS    0x3502
enum imx535_gain_rts {
	IMX535_GAIN_AT_CURR_FRAME = 8,
	IMX535_GAIN_AT_NEXT_FRAME = 9,
};

#define IMX535_REG_GAIN     0x3514
#define IMX535_GAIN_MIN		0
#define IMX535_GAIN_MAX		480
#define IMX535_GAIN_STEP	1
#define IMX535_GAIN_DEFAULT	60

#define IMX535_REG_3521     0x3521
#define IMX535_3521_DEFAULT 0xA9

#define IMX535_REG_3546     0x3546
#define IMX535_3546_DEFAULT 0x2A

#define IMX535_REG_BLKLEVEL    0x35B4

static const u16 imx535_blklevels_vals[IMX535_BIT_WIDTH_COUNT] = {
	[IMX535_BIT_WIDTH_10BIT] = 0x003C,
	[IMX535_BIT_WIDTH_12BIT] = 0x00F0,
	[IMX535_BIT_WIDTH_8BIT] = 0x000F,
};

#define IMX535_REG_LANESEL 0x3904
enum imx535_lanesel_slvs_ec {
	IMX535_LANESEL_SLVS_EC_8 = 0,
	IMX535_LANESEL_SLVS_EC_4 = 2,
	IMX535_LANESEL_SLVS_EC_2 = 3,
	IMX535_LANESEL_SLVS_EC_1 = 4,
};
#define IMX535_LANESEL_SLVS_EC_COUNT 4

enum imx535_lane_idx {
	IMX535_LANE_IDX_8 = 0,
	IMX535_LANE_IDX_4 = 1,
	IMX535_LANE_IDX_2 = 2,
	IMX535_LANE_IDX_1 = 3,
};
#define IMX535_LANE_IDX_COUNT  4

#define IMX535_REG_CRC_ECC_MODE   0x3A00
#define IMX535_REG_CRC_ECC_MODE_DEFAULT 0xD1
#define IMX535_CRC_ECC_MODE_BASE  0xC1
#define IMX535_CRC_ECC_MODE_SHIFT 4
#define IMX535_CRC_ECC_MODE_MASK  0x03
enum imx535_crc_ecc_mode {
	IMX535_CRC_ECC_WITHOUT = 0,
	IMX535_CRC_ECC_WITH_CRC = 1,
	IMX535_CRC_ECC_WITH_ECC_2_BYTE = 2,
	IMX535_CRC_ECC_WITH_ECC_4_BYTE = 3,
};

#define IMX535_REG_3A0C 0x3A0C
static const u8 imx535_3a0c_vals[IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_SLVS_EC_FREQ_4_752_Gbps] = 0x18,
	[IMX535_SLVS_EC_FREQ_2_376_Gbps] = 0x0B,
	[IMX535_SLVS_EC_FREQ_1_188_Gbps] = 0x05,
};

#define IMX535_REG_4056 0x4056
#define IMX535_4056_DEFAULT 0x23

#define IMX535_REG_4096 0x4096
#define IMX535_4096_DEFAULT 0x23

enum imx535_inck_freq {
    IMX535_INCK_74_25_MHZ = 0,
    IMX535_INCK_54_MHZ,
    IMX535_INCK_37_125_MHZ,
};
#define IMX535_INCK_FREQ_COUNT 3

#define IMX535_INPUT_CLOCK_FREQ_HZ 74250000

#define imx535_VTS_MAX			    0xFFFF

#define imx535_PPL_DEFAULT		    5352
#define imx535_FOV_H                4208
#define imx535_FOV_V                3120
#define imx535_DIG_CROP_PADDING     4

/* Exposure control */
#define imx535_EXPOSURE_MIN		4
#define imx535_EXPOSURE_STEP	1
#define imx535_EXPOSURE_DEFAULT	800
#define imx535_EXPOSURE_MAX		65535

#define LOWER_8BIT(x)    ((u8)((x) & 0xFF))
#define UPPER_8BIT(x)    ((u8)(((x) >> 8) & 0xFF))

struct imx535_reg {
	u16 address;
	u8 val;
};

struct imx535_reg_list {
	u32 num_of_regs;
	const struct imx535_reg *regs;
};

struct imx535_link_freq_config {
	u32 pixels_per_line;
	struct imx535_reg_list reg_list;
};

struct imx535_config {
	enum imx535_lane_idx lane_idx;
	enum imx535_slvs_ec_freq slvs_ec_freq;
	enum imx535_bit_width bit_width;
	enum imx535_inck_freq inck_freq;
};

struct imx535_mode {
	u32 width;
	u32 height;
	u32 fps_num;
	u32 fps_den;
	u32 vmax;
	const struct imx535_config *config;
	struct imx535_reg_list reg_list;
};

struct imx535 {
	struct v4l2_subdev sd;
	struct media_pad pad;

	struct v4l2_ctrl_handler ctrl_handler;
	/* V4L2 Controls */
	struct v4l2_ctrl *link_freq;
	struct v4l2_ctrl *vblank;
	struct v4l2_ctrl *hblank;
	struct v4l2_ctrl *exposure;

	/* Current mode */
	const struct imx535_mode *cur_mode;
	const struct imx535_mode *available_modes;
	unsigned int num_available_modes;

	u32 total_lanes;
	u32 mbus_code;
	enum imx535_lane_idx lane_idx;
	enum imx535_slvs_ec_freq slvs_ec_freq;
	enum imx535_bit_width bit_width;
	enum imx535_inck_freq inck_freq;

	/*
	 * Mutex for serialized access:
	 * Protect sensor module set pad format and start/stop streaming safely.
	 */
	struct mutex mutex;

	struct clk *clk;
};

struct imx535_lane_cfg {
	u8 lanesel_regval;
};

static const struct imx535_lane_cfg imx535_slvs_ec_lane_cfgs[IMX535_LANE_IDX_COUNT] = {
	[IMX535_LANE_IDX_8] = { .lanesel_regval = IMX535_LANESEL_SLVS_EC_8 },
	[IMX535_LANE_IDX_4] = { .lanesel_regval = IMX535_LANESEL_SLVS_EC_4 },
	[IMX535_LANE_IDX_2] = { .lanesel_regval = IMX535_LANESEL_SLVS_EC_2 },
	[IMX535_LANE_IDX_1] = { .lanesel_regval = IMX535_LANESEL_SLVS_EC_1 },
};

static const struct imx535_reg slvs_ec_incksel_st_74_25_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_ST0, 0x0A },
	{ IMX535_REG_INCKSEL_ST1, 0x22 },
	{ IMX535_REG_INCKSEL_ST2, 0xB1 },
	{ IMX535_REG_INCKSEL_ST3, 0x40 },
	{ IMX535_REG_INCKSEL_ST4, 0x04 },
	{ IMX535_REG_INCKSEL_ST5, 0x3A },
};

static const struct imx535_reg slvs_ec_incksel_st_54_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_ST0, 0xF0 },
	{ IMX535_REG_INCKSEL_ST1, 0xD2 },
	{ IMX535_REG_INCKSEL_ST2, 0x80 },
	{ IMX535_REG_INCKSEL_ST3, 0x18 },
	{ IMX535_REG_INCKSEL_ST4, 0x03 },
	{ IMX535_REG_INCKSEL_ST5, 0x2A },
};

static const struct imx535_reg slvs_ec_incksel_st_37_125_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_ST0, 0x05 },
	{ IMX535_REG_INCKSEL_ST1, 0x91 },
	{ IMX535_REG_INCKSEL_ST2, 0x50 },
	{ IMX535_REG_INCKSEL_ST3, 0x20 },
	{ IMX535_REG_INCKSEL_ST4, 0x02 },
	{ IMX535_REG_INCKSEL_ST5, 0x1D },
};

static const struct imx535_reg_list slvs_ec_incksel_st_configs[IMX535_INCK_FREQ_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_INCK_74_25_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_74_25_mhz_regs),
			.regs = slvs_ec_incksel_st_74_25_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_74_25_mhz_regs),
			.regs = slvs_ec_incksel_st_74_25_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_74_25_mhz_regs),
			.regs = slvs_ec_incksel_st_74_25_mhz_regs,
		},
	},
	[IMX535_INCK_54_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_54_mhz_regs),
			.regs = slvs_ec_incksel_st_54_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_54_mhz_regs),
			.regs = slvs_ec_incksel_st_54_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_54_mhz_regs),
			.regs = slvs_ec_incksel_st_54_mhz_regs,
		},
	},
	[IMX535_INCK_37_125_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_37_125_mhz_regs),
			.regs = slvs_ec_incksel_st_37_125_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_37_125_mhz_regs),
			.regs = slvs_ec_incksel_st_37_125_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_st_37_125_mhz_regs),
			.regs = slvs_ec_incksel_st_37_125_mhz_regs,
		},
	},
};

static const struct imx535_reg slvs_ec_incksel_n_74_25_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_N0, 0x80 },
	{ IMX535_REG_INCKSEL_N1, 0x05 },
	{ IMX535_REG_INCKSEL_N2, 0xE0 },
	{ IMX535_REG_INCKSEL_N3, 0x00 },
};

static const struct imx535_reg slvs_ec_incksel_n_54_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_N0, 0x80 },
	{ IMX535_REG_INCKSEL_N1, 0x05 },
	{ IMX535_REG_INCKSEL_N2, 0x34 },
	{ IMX535_REG_INCKSEL_N3, 0x01 },
};

static const struct imx535_reg slvs_ec_incksel_n_37_125_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_N0, 0x40 },
	{ IMX535_REG_INCKSEL_N1, 0x05 },
	{ IMX535_REG_INCKSEL_N2, 0xE0 },
	{ IMX535_REG_INCKSEL_N3, 0x00 },
};

static const struct imx535_reg_list slvs_ec_incksel_n_configs[IMX535_INCK_FREQ_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_INCK_74_25_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_74_25_mhz_regs),
			.regs = slvs_ec_incksel_n_74_25_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_74_25_mhz_regs),
			.regs = slvs_ec_incksel_n_74_25_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_74_25_mhz_regs),
			.regs = slvs_ec_incksel_n_74_25_mhz_regs,
		},
	},
	[IMX535_INCK_54_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_54_mhz_regs),
			.regs = slvs_ec_incksel_n_54_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_54_mhz_regs),
			.regs = slvs_ec_incksel_n_54_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_54_mhz_regs),
			.regs = slvs_ec_incksel_n_54_mhz_regs,
		},
	},
	[IMX535_INCK_37_125_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_37_125_mhz_regs),
			.regs = slvs_ec_incksel_n_37_125_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_37_125_mhz_regs),
			.regs = slvs_ec_incksel_n_37_125_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_n_37_125_mhz_regs),
			.regs = slvs_ec_incksel_n_37_125_mhz_regs,
		},
	},
};

static const struct imx535_reg slvs_ec_incksel_s_74_25_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_S0, 0x80 },
	{ IMX535_REG_INCKSEL_S1, 0x05 },
	{ IMX535_REG_INCKSEL_S2, 0xE0 },
	{ IMX535_REG_INCKSEL_S3, 0x00 },
};

static const struct imx535_reg slvs_ec_incksel_s_54_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_S0, 0x80 },
	{ IMX535_REG_INCKSEL_S1, 0x05 },
	{ IMX535_REG_INCKSEL_S2, 0x34 },
	{ IMX535_REG_INCKSEL_S3, 0x01 },
};

static const struct imx535_reg slvs_ec_incksel_s_37_125_mhz_regs[] = {
	{ IMX535_REG_INCKSEL_S0, 0x40 },
	{ IMX535_REG_INCKSEL_S1, 0x05 },
	{ IMX535_REG_INCKSEL_S2, 0xE0 },
	{ IMX535_REG_INCKSEL_S3, 0x00 },
};

static const struct imx535_reg_list slvs_ec_incksel_s_configs[IMX535_INCK_FREQ_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_INCK_74_25_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_74_25_mhz_regs),
			.regs = slvs_ec_incksel_s_74_25_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_74_25_mhz_regs),
			.regs = slvs_ec_incksel_s_74_25_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_74_25_mhz_regs),
			.regs = slvs_ec_incksel_s_74_25_mhz_regs,
		},
	},
	[IMX535_INCK_54_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_54_mhz_regs),
			.regs = slvs_ec_incksel_s_54_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_54_mhz_regs),
			.regs = slvs_ec_incksel_s_54_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_54_mhz_regs),
			.regs = slvs_ec_incksel_s_54_mhz_regs,
		},
	},
	[IMX535_INCK_37_125_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_37_125_mhz_regs),
			.regs = slvs_ec_incksel_s_37_125_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_37_125_mhz_regs),
			.regs = slvs_ec_incksel_s_37_125_mhz_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_s_37_125_mhz_regs),
			.regs = slvs_ec_incksel_s_37_125_mhz_regs,
		},
	},
};

static const struct imx535_reg slvs_ec_incksel_d_74_25_mhz_4_752_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x20 },
	{ IMX535_REG_INCKSEL_D3, 0xC0 },
};

static const struct imx535_reg slvs_ec_incksel_d_74_25_mhz_2_376_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x20 },
	{ IMX535_REG_INCKSEL_D3, 0xD0 },
};

static const struct imx535_reg slvs_ec_incksel_d_74_25_mhz_1_188_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x20 },
	{ IMX535_REG_INCKSEL_D3, 0xE0 },
};

static const struct imx535_reg slvs_ec_incksel_d_54_mhz_4_752_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x2C },
	{ IMX535_REG_INCKSEL_D3, 0xC0 },
};

static const struct imx535_reg slvs_ec_incksel_d_54_mhz_2_376_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x2C },
	{ IMX535_REG_INCKSEL_D3, 0xD0 },
};

static const struct imx535_reg slvs_ec_incksel_d_54_mhz_1_188_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x2C },
	{ IMX535_REG_INCKSEL_D3, 0xE0 },
};

static const struct imx535_reg slvs_ec_incksel_d_37_125_mhz_4_752_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x40 },
	{ IMX535_REG_INCKSEL_D3, 0xC0 },
};

static const struct imx535_reg slvs_ec_incksel_d_37_125_mhz_2_376_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x40 },
	{ IMX535_REG_INCKSEL_D3, 0xD0 },
};

static const struct imx535_reg slvs_ec_incksel_d_37_125_mhz_1_188_mbps_regs[] = {
	{ IMX535_REG_INCKSEL_D0, 0x10 },
	{ IMX535_REG_INCKSEL_D1, 0x14 },
	{ IMX535_REG_INCKSEL_D2, 0x40 },
	{ IMX535_REG_INCKSEL_D3, 0xE0 },
};

static const struct imx535_reg_list slvs_ec_incksel_d_configs[IMX535_INCK_FREQ_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_INCK_74_25_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_74_25_mhz_4_752_mbps_regs),
			.regs = slvs_ec_incksel_d_74_25_mhz_4_752_mbps_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_74_25_mhz_2_376_mbps_regs),
			.regs = slvs_ec_incksel_d_74_25_mhz_2_376_mbps_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_74_25_mhz_1_188_mbps_regs),
			.regs = slvs_ec_incksel_d_74_25_mhz_1_188_mbps_regs,
		},
	},
	[IMX535_INCK_54_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_54_mhz_4_752_mbps_regs),
			.regs = slvs_ec_incksel_d_54_mhz_4_752_mbps_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_54_mhz_2_376_mbps_regs),
			.regs = slvs_ec_incksel_d_54_mhz_2_376_mbps_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_54_mhz_1_188_mbps_regs),
			.regs = slvs_ec_incksel_d_54_mhz_1_188_mbps_regs,
		},
	},
	[IMX535_INCK_37_125_MHZ] = {
		[IMX535_SLVS_EC_FREQ_4_752_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_37_125_mhz_4_752_mbps_regs),
			.regs = slvs_ec_incksel_d_37_125_mhz_4_752_mbps_regs,
		},
		[IMX535_SLVS_EC_FREQ_2_376_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_37_125_mhz_2_376_mbps_regs),
			.regs = slvs_ec_incksel_d_37_125_mhz_2_376_mbps_regs,
		},
		[IMX535_SLVS_EC_FREQ_1_188_Gbps] = {
			.num_of_regs = ARRAY_SIZE(slvs_ec_incksel_d_37_125_mhz_1_188_mbps_regs),
			.regs = slvs_ec_incksel_d_37_125_mhz_1_188_mbps_regs,
		},
	},
};

// IMX535_SLVS_EC_FREQ Index: 0: 4.752 Gbps, 1: 2.376 Gbps, 2: 1.188 Gbps
static const u8 imx535_slvs_ec_gmrwt_vals[IMX535_BIT_WIDTH_COUNT][IMX535_LANE_IDX_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_BIT_WIDTH_10BIT] = {
		[IMX535_LANE_IDX_8] = { 0x10, 0x0C, 0x08 },
		[IMX535_LANE_IDX_4] = { 0x0C, 0x08, 0x04 },
		[IMX535_LANE_IDX_2] = { 0x08, 0x04, 0x04 },
		[IMX535_LANE_IDX_1] = { 0x04, 0x04, 0x04 },
	},
	[IMX535_BIT_WIDTH_12BIT] = {
		[IMX535_LANE_IDX_8] = { 0x0C, 0x08, 0x04 },
		[IMX535_LANE_IDX_4] = { 0x08, 0x04, 0x04 },
		[IMX535_LANE_IDX_2] = { 0x04, 0x04, 0x04 },
		[IMX535_LANE_IDX_1] = { 0x04, 0x04, 0x04 },
	},
	[IMX535_BIT_WIDTH_8BIT] = {
		[IMX535_LANE_IDX_8] = { 0x10, 0x0C, 0x08 },
		[IMX535_LANE_IDX_4] = { 0x0C, 0x08, 0x04 },
		[IMX535_LANE_IDX_2] = { 0x08, 0x04, 0x04 },
		[IMX535_LANE_IDX_1] = { 0x04, 0x04, 0x04 },
	},
};

static const u8 imx535_slvs_ec_gmtwt_vals[IMX535_BIT_WIDTH_COUNT][IMX535_LANE_IDX_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_BIT_WIDTH_10BIT] = {
		[IMX535_LANE_IDX_8] = {	0x70, 0x40, 0x20 },
		[IMX535_LANE_IDX_4] = { 0x40, 0x24, 0x14 },
		[IMX535_LANE_IDX_2] = { 0x24, 0x14, 0x0C },
		[IMX535_LANE_IDX_1] = { 0x14, 0x0C, 0x08 },
	},
	[IMX535_BIT_WIDTH_12BIT] = {
		[IMX535_LANE_IDX_8] = { 0x4C, 0x34, 0x1C },
		[IMX535_LANE_IDX_4] = { 0x38, 0x1C, 0x10 },
		[IMX535_LANE_IDX_2] = { 0x1C, 0x10, 0x08 },
		[IMX535_LANE_IDX_1] = { 0x10, 0x08, 0x04 },
	},
	[IMX535_BIT_WIDTH_8BIT] = {
		[IMX535_LANE_IDX_8] = { 0x74, 0x4C, 0x28 },
		[IMX535_LANE_IDX_4] = { 0x50, 0x28, 0x14 },
		[IMX535_LANE_IDX_2] = { 0x2C, 0x18, 0x0C },
		[IMX535_LANE_IDX_1] = { 0x18, 0x0C, 0x08 },
	},
};

static const u8 imx535_slvs_ec_gsdly_vals[IMX535_BIT_WIDTH_COUNT][IMX535_LANE_IDX_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_BIT_WIDTH_10BIT] = {
		[IMX535_LANE_IDX_8] = { 0x0C, 0x1C, 0x10 },
		[IMX535_LANE_IDX_4] = { 0x1C, 0x10, 0x08 },
		[IMX535_LANE_IDX_2] = { 0x10, 0x08, 0x04 },
		[IMX535_LANE_IDX_1] = { 0x08, 0x04, 0x04 },
	},
	[IMX535_BIT_WIDTH_12BIT] = {
		[IMX535_LANE_IDX_8] = { 0x20, 0x18, 0x0C },
		[IMX535_LANE_IDX_4] = { 0x18, 0x0C, 0x08 },
		[IMX535_LANE_IDX_2] = { 0x0C, 0x08, 0x04 },
		[IMX535_LANE_IDX_1] = { 0x08, 0x04, 0x04 },
	},
	[IMX535_BIT_WIDTH_8BIT] = {
		[IMX535_LANE_IDX_8] = { 0x34, 0x20, 0x10 },
		[IMX535_LANE_IDX_4] = { 0x24, 0x14, 0x0C },
		[IMX535_LANE_IDX_2] = { 0x14, 0x0C, 0x08 },
		[IMX535_LANE_IDX_1] = { 0x0C, 0x08, 0x04 },
	},
};

static const u16 imx535_slvs_ec_hmax_vals[IMX535_BIT_WIDTH_COUNT][IMX535_LANE_IDX_COUNT][IMX535_SLVS_EC_FREQ_COUNT] = {
	[IMX535_BIT_WIDTH_10BIT] = {
		[IMX535_LANE_IDX_8] = { 0x007C, 0x00E3, 0x01C1 },
		[IMX535_LANE_IDX_4] = { 0x00DD, 0x01B3, 0x0366 },
		[IMX535_LANE_IDX_2] = { 0x01AD, 0x035A, 0x06B4 },
		[IMX535_LANE_IDX_1] = { 0x0355, 0x06AA, 0x0D54 },
	},
	[IMX535_BIT_WIDTH_12BIT] = {
		[IMX535_LANE_IDX_8] = { 0x00BE, 0x0117, 0x022A },
		[IMX535_LANE_IDX_4] = { 0x0101, 0x0201, 0x0402 },
		[IMX535_LANE_IDX_2] = { 0x01FF, 0x03FE, 0x07FC },
		[IMX535_LANE_IDX_1] = { 0x03F9, 0x07F2, 0x0FE4 },
	},
	[IMX535_BIT_WIDTH_8BIT] = {
		[IMX535_LANE_IDX_8] = { 0x007A, 0x00C1, 0x017C },
		[IMX535_LANE_IDX_4] = { 0x00B6, 0x0165, 0x02C6 },
		[IMX535_LANE_IDX_2] = { 0x0158, 0x02AF, 0x055E },
		[IMX535_LANE_IDX_1] = { 0x02AE, 0x055B, 0x0AB5 },
	},
};

static const struct imx535_reg imx535_stop_operation_regs[] = {
	{ IMX535_REG_STANDBY, IMX535_STANDBY_OP },
	{ IMX535_REG_XMSTA, IMX535_MASTER_STOP }
};

static const struct imx535_reg imx535_start_operation_regs[] = {
	{ IMX535_REG_STANDBY, IMX535_NORMAL_OP },
	{ IMX535_REG_XMSTA, IMX535_MASTER_START }
};

static const struct imx535_reg imx535_common_regs[] = {
	{ IMX535_REG_SLVS_TYPE, IMX535_SLVS_EC },
	{ IMX535_REG_HVMODE, IMX535_HV_ALL_PIXEL },
	{ IMX535_REG_HV_DIRECTION, IMX535_NORMAL },
	{ IMX535_REG_3521, IMX535_3521_DEFAULT },
	{ IMX535_REG_3546, IMX535_3546_DEFAULT },
	{ IMX535_REG_CRC_ECC_MODE, IMX535_REG_CRC_ECC_MODE_DEFAULT },
};

static const struct imx535_reg imx535_3840_2160_regs[] = {
	{ IMX535_REG_ROI_MODE, IMX535_ROI_MODE },
	{ IMX535_REG_FID0_ROI_EN, IMX535_FID0_ROI_EN_DEFAULT },
	IMX535_REG16(IMX535_REG_FID0_ROIPH1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_WIDTH - 3840) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIPV1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_HEIGHT - 2160) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWH1, ALIGN_DOWN(3840, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWV1, ALIGN_DOWN(2160, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_VOPB_VBLK_HWIDTH, 3840),
	IMX535_REG16(IMX535_REG_FINFO_HWIDTH, 3840),
};

// Unable to support true 1080p during the requirement of multiple of 16 alignment for ROI
static const struct imx535_reg imx535_1920_1072_regs[] = {
	{ IMX535_REG_ROI_MODE, IMX535_ROI_MODE },
	{ IMX535_REG_FID0_ROI_EN, IMX535_FID0_ROI_EN_DEFAULT },
	IMX535_REG16(IMX535_REG_FID0_ROIPH1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_WIDTH - 1920) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIPV1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_HEIGHT - 1072) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWH1, ALIGN_DOWN(1920, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWV1, ALIGN_DOWN(1072, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_VOPB_VBLK_HWIDTH, 1920),  // 1920
	IMX535_REG16(IMX535_REG_FINFO_HWIDTH, 1920),
};

static const struct imx535_reg imx535_1600_896_regs[] = {
	{ IMX535_REG_ROI_MODE, IMX535_ROI_MODE },
	{ IMX535_REG_FID0_ROI_EN, IMX535_FID0_ROI_EN_DEFAULT },
	IMX535_REG16(IMX535_REG_FID0_ROIPH1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_WIDTH - 1600) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIPV1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_HEIGHT - 896) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWH1, ALIGN_DOWN(1600, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWV1, ALIGN_DOWN(896, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_VOPB_VBLK_HWIDTH, 1600),
	IMX535_REG16(IMX535_REG_FINFO_HWIDTH, 1600),
};

static const struct imx535_reg imx535_1440_800_regs[] = {
	{ IMX535_REG_ROI_MODE, IMX535_ROI_MODE },
	{ IMX535_REG_FID0_ROI_EN, IMX535_FID0_ROI_EN_DEFAULT },
	IMX535_REG16(IMX535_REG_FID0_ROIPH1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_WIDTH - 1440) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIPV1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_HEIGHT - 800) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWH1, ALIGN_DOWN(1440, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWV1, ALIGN_DOWN(800, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_VOPB_VBLK_HWIDTH, 1440),
	IMX535_REG16(IMX535_REG_FINFO_HWIDTH, 1440),
};

static const struct imx535_reg imx535_1280_720_regs[] = {
	{ IMX535_REG_ROI_MODE, IMX535_ROI_MODE },
	{ IMX535_REG_FID0_ROI_EN, IMX535_FID0_ROI_EN_DEFAULT },
	IMX535_REG16(IMX535_REG_FID0_ROIPH1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_WIDTH - 1280) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIPV1, ALIGN_DOWN((IMX535_MAX_RESOLUTION_HEIGHT - 720) / 2, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWH1, ALIGN_DOWN(1280, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWV1, ALIGN_DOWN(720, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_VOPB_VBLK_HWIDTH, 1280),
	IMX535_REG16(IMX535_REG_FINFO_HWIDTH, 1280),
};

static const struct imx535_reg imx535_4096_2992_regs[] = {
	{ IMX535_REG_ROI_MODE, IMX535_ROI_MODE },
	{ IMX535_REG_FID0_ROI_EN, IMX535_FID0_ROI_EN_DEFAULT },
	IMX535_REG16(IMX535_REG_FID0_ROIPH1, 16),
	IMX535_REG16(IMX535_REG_FID0_ROIPV1, 16),
	IMX535_REG16(IMX535_REG_FID0_ROIWH1, ALIGN_DOWN(4096, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_FID0_ROIWV1, ALIGN_DOWN(2992, IMX535_FID0_ROI_ALIGNMENT)),
	IMX535_REG16(IMX535_REG_VOPB_VBLK_HWIDTH, 4096),
	IMX535_REG16(IMX535_REG_FINFO_HWIDTH, 4096),
};

static const struct imx535_config imx535_cfg_1lane_8bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_8BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_2lane_8bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_2,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_8BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_4lane_8bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_4,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_8BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_10bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_10BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_2lane_10bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_2,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_10BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_4lane_10bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_4,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_10BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_12bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_12BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_2lane_12bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_2,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_12BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_4lane_12bit_1188 = {
	.lane_idx = IMX535_LANE_IDX_4,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps,
	.bit_width = IMX535_BIT_WIDTH_12BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_8bit_2376 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_2_376_Gbps,
	.bit_width = IMX535_BIT_WIDTH_8BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_2lane_8bit_2376 = {
	.lane_idx = IMX535_LANE_IDX_2,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_2_376_Gbps,
	.bit_width = IMX535_BIT_WIDTH_8BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_10bit_2376 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_2_376_Gbps,
	.bit_width = IMX535_BIT_WIDTH_10BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_2lane_10bit_2376 = {
	.lane_idx = IMX535_LANE_IDX_2,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_2_376_Gbps,
	.bit_width = IMX535_BIT_WIDTH_10BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_12bit_2376 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_2_376_Gbps,
	.bit_width = IMX535_BIT_WIDTH_12BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_2lane_12bit_2376 = {
	.lane_idx = IMX535_LANE_IDX_2,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_2_376_Gbps,
	.bit_width = IMX535_BIT_WIDTH_12BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_8bit_4752 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_4_752_Gbps,
	.bit_width = IMX535_BIT_WIDTH_8BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_10bit_4752 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_4_752_Gbps,
	.bit_width = IMX535_BIT_WIDTH_10BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static const struct imx535_config imx535_cfg_1lane_12bit_4752 = {
	.lane_idx = IMX535_LANE_IDX_1,
	.slvs_ec_freq = IMX535_SLVS_EC_FREQ_4_752_Gbps,
	.bit_width = IMX535_BIT_WIDTH_12BIT,
	.inck_freq = IMX535_INCK_74_25_MHZ,
};

static bool imx535_config_match(const struct imx535_config *a,
				const struct imx535_config *b)
{
	return a->lane_idx == b->lane_idx &&
	       a->slvs_ec_freq == b->slvs_ec_freq &&
	       a->bit_width == b->bit_width &&
	       a->inck_freq == b->inck_freq;
}

static const struct imx535_mode supported_modes[] = {
	// 4096x2992 - 1188 Mbps, 8-bit
	{
		.width = 4096, .height = 2992, .fps_num = 86, .fps_den = 10,
		.vmax = 3161,
		.config = &imx535_cfg_1lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 170, .fps_den = 10,
		.vmax = 3173,
		.config = &imx535_cfg_2lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 328, .fps_den = 10,
		.vmax = 3189,
		.config = &imx535_cfg_4lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 1188 Mbps, 10-bit
	{
		.width = 4096, .height = 2992, .fps_num = 69, .fps_den = 10,
		.vmax = 3161,
		.config = &imx535_cfg_1lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 137, .fps_den = 10,
		.vmax = 3169,
		.config = &imx535_cfg_2lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 268, .fps_den = 10,
		.vmax = 3185,
		.config = &imx535_cfg_4lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 1188 Mbps, 12-bit
	{
		.width = 4096, .height = 2992, .fps_num = 58, .fps_den = 10,
		.vmax = 3157,
		.config = &imx535_cfg_1lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 115, .fps_den = 10,
		.vmax = 3161,
		.config = &imx535_cfg_2lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 228, .fps_den = 10,
		.vmax = 3173,
		.config = &imx535_cfg_4lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 2376 Mbps, 8-bit
	{
		.width = 4096, .height = 2992, .fps_num = 171, .fps_den = 10,
		.vmax = 3169,
		.config = &imx535_cfg_1lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 339, .fps_den = 10,
		.vmax = 3189,
		.config = &imx535_cfg_2lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 2376 Mbps, 10-bit
	{
		.width = 4096, .height = 2992, .fps_num = 138, .fps_den = 10,
		.vmax = 3165,
		.config = &imx535_cfg_1lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 272, .fps_den = 10,
		.vmax = 3181,
		.config = &imx535_cfg_2lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 2376 Mbps, 12-bit
	{
		.width = 4096, .height = 2992, .fps_num = 115, .fps_den = 10,
		.vmax = 3161,
		.config = &imx535_cfg_1lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	{
		.width = 4096, .height = 2992, .fps_num = 229, .fps_den = 10,
		.vmax = 3173,
		.config = &imx535_cfg_2lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 4752 Mbps, 8-bit
	{
		.width = 4096, .height = 2992, .fps_num = 340, .fps_den = 10,
		.vmax = 3185,
		.config = &imx535_cfg_1lane_8bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 4752 Mbps, 10-bit
	{
		.width = 4096, .height = 2992, .fps_num = 274, .fps_den = 10,
		.vmax = 3177,
		.config = &imx535_cfg_1lane_10bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 4096x2992 - 4752 Mbps, 12-bit
	{
		.width = 4096, .height = 2992, .fps_num = 230, .fps_den = 10,
		.vmax = 3173,
		.config = &imx535_cfg_1lane_12bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_4096_2992_regs), .regs = imx535_4096_2992_regs },
	},
	// 3840x2160 - 1188 Mbps, 8-bit
	{
		.width = 3840, .height = 2160, .fps_num = 116, .fps_den = 10,
		.vmax = 2329,
		.config = &imx535_cfg_1lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 231, .fps_den = 10,
		.vmax = 2341,
		.config = &imx535_cfg_2lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 444, .fps_den = 10,
		.vmax = 2357,
		.config = &imx535_cfg_4lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 1188 Mbps, 10-bit
	{
		.width = 3840, .height = 2160, .fps_num = 93, .fps_den = 10,
		.vmax = 2329,
		.config = &imx535_cfg_1lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 185, .fps_den = 10,
		.vmax = 2337,
		.config = &imx535_cfg_2lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 363, .fps_den = 10,
		.vmax = 2353,
		.config = &imx535_cfg_4lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 1188 Mbps, 12-bit
	{
		.width = 3840, .height = 2160, .fps_num = 79, .fps_den = 10,
		.vmax = 2325,
		.config = &imx535_cfg_1lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 156, .fps_den = 10,
		.vmax = 2329,
		.config = &imx535_cfg_2lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 309, .fps_den = 10,
		.vmax = 2341,
		.config = &imx535_cfg_4lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 2376 Mbps, 8-bit
	{
		.width = 3840, .height = 2160, .fps_num = 232, .fps_den = 10,
		.vmax = 2337,
		.config = &imx535_cfg_1lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 459, .fps_den = 10,
		.vmax = 2357,
		.config = &imx535_cfg_2lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 2376 Mbps, 10-bit
	{
		.width = 3840, .height = 2160, .fps_num = 187, .fps_den = 10,
		.vmax = 2333,
		.config = &imx535_cfg_1lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 368, .fps_den = 10,
		.vmax = 2349,
		.config = &imx535_cfg_2lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 2376 Mbps, 12-bit
	{
		.width = 3840, .height = 2160, .fps_num = 157, .fps_den = 10,
		.vmax = 2329,
		.config = &imx535_cfg_1lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	{
		.width = 3840, .height = 2160, .fps_num = 310, .fps_den = 10,
		.vmax = 2341,
		.config = &imx535_cfg_2lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 4752 Mbps, 8-bit
	{
		.width = 3840, .height = 2160, .fps_num = 460, .fps_den = 10,
		.vmax = 2353,
		.config = &imx535_cfg_1lane_8bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 4752 Mbps, 10-bit
	{
		.width = 3840, .height = 2160, .fps_num = 371, .fps_den = 10,
		.vmax = 2345,
		.config = &imx535_cfg_1lane_10bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 3840x2160 - 4752 Mbps, 12-bit
	{
		.width = 3840, .height = 2160, .fps_num = 312, .fps_den = 10,
		.vmax = 2341,
		.config = &imx535_cfg_1lane_12bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_3840_2160_regs), .regs = imx535_3840_2160_regs },
	},
	// 1920x1072 - 1188 Mbps, 8-bit
	{
		.width = 1920, .height = 1072, .fps_num = 218, .fps_den = 10,
		.vmax = 1241,
		.config = &imx535_cfg_1lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 431, .fps_den = 10,
		.vmax = 1253,
		.config = &imx535_cfg_2lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 824, .fps_den = 10,
		.vmax = 1269,
		.config = &imx535_cfg_4lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 1188 Mbps, 10-bit
	{
		.width = 1920, .height = 1072, .fps_num = 175, .fps_den = 10,
		.vmax = 1241,
		.config = &imx535_cfg_1lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 346, .fps_den = 10,
		.vmax = 1249,
		.config = &imx535_cfg_2lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 675, .fps_den = 10,
		.vmax = 1265,
		.config = &imx535_cfg_4lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 1188 Mbps, 12-bit
	{
		.width = 1920, .height = 1072, .fps_num = 148, .fps_den = 10,
		.vmax = 1237,
		.config = &imx535_cfg_1lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 293, .fps_den = 10,
		.vmax = 1241,
		.config = &imx535_cfg_2lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 577, .fps_den = 10,
		.vmax = 1253,
		.config = &imx535_cfg_4lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 2376 Mbps, 8-bit
	{
		.width = 1920, .height = 1072, .fps_num = 434, .fps_den = 10,
		.vmax = 1249,
		.config = &imx535_cfg_1lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 852, .fps_den = 10,
		.vmax = 1269,
		.config = &imx535_cfg_2lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 2376 Mbps, 10-bit
	{
		.width = 1920, .height = 1072, .fps_num = 350, .fps_den = 10,
		.vmax = 1245,
		.config = &imx535_cfg_1lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 686, .fps_den = 10,
		.vmax = 1261,
		.config = &imx535_cfg_2lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 2376 Mbps, 12-bit
	{
		.width = 1920, .height = 1072, .fps_num = 294, .fps_den = 10,
		.vmax = 1241,
		.config = &imx535_cfg_1lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	{
		.width = 1920, .height = 1072, .fps_num = 580, .fps_den = 10,
		.vmax = 1253,
		.config = &imx535_cfg_2lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 4752 Mbps, 8-bit
	{
		.width = 1920, .height = 1072, .fps_num = 856, .fps_den = 10,
		.vmax = 1265,
		.config = &imx535_cfg_1lane_8bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 4752 Mbps, 10-bit
	{
		.width = 1920, .height = 1072, .fps_num = 693, .fps_den = 10,
		.vmax = 1257,
		.config = &imx535_cfg_1lane_10bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1920x1072 - 4752 Mbps, 12-bit
	{
		.width = 1920, .height = 1072, .fps_num = 583, .fps_den = 10,
		.vmax = 1253,
		.config = &imx535_cfg_1lane_12bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1920_1072_regs), .regs = imx535_1920_1072_regs },
	},
	// 1280x720 - 1188 Mbps, 8-bit
	{
		.width = 1280, .height = 720, .fps_num = 305, .fps_den = 10,
		.vmax = 889,
		.config = &imx535_cfg_1lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 600, .fps_den = 10,
		.vmax = 901,
		.config = &imx535_cfg_2lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 1140, .fps_den = 10,
		.vmax = 917,
		.config = &imx535_cfg_4lane_8bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 1188 Mbps, 10-bit
	{
		.width = 1280, .height = 720, .fps_num = 245, .fps_den = 10,
		.vmax = 889,
		.config = &imx535_cfg_1lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 482, .fps_den = 10,
		.vmax = 897,
		.config = &imx535_cfg_2lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 935, .fps_den = 10,
		.vmax = 913,
		.config = &imx535_cfg_4lane_10bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 1188 Mbps, 12-bit
	{
		.width = 1280, .height = 720, .fps_num = 206, .fps_den = 10,
		.vmax = 885,
		.config = &imx535_cfg_1lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 409, .fps_den = 10,
		.vmax = 889,
		.config = &imx535_cfg_2lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 803, .fps_den = 10,
		.vmax = 901,
		.config = &imx535_cfg_4lane_12bit_1188,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 2376 Mbps, 8-bit
	{
		.width = 1280, .height = 720, .fps_num = 604, .fps_den = 10,
		.vmax = 897,
		.config = &imx535_cfg_1lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 1178, .fps_den = 10,
		.vmax = 917,
		.config = &imx535_cfg_2lane_8bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 2376 Mbps, 10-bit
	{
		.width = 1280, .height = 720, .fps_num = 487, .fps_den = 10,
		.vmax = 893,
		.config = &imx535_cfg_1lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 952, .fps_den = 10,
		.vmax = 909,
		.config = &imx535_cfg_2lane_10bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 2376 Mbps, 12-bit
	{
		.width = 1280, .height = 720, .fps_num = 411, .fps_den = 10,
		.vmax = 889,
		.config = &imx535_cfg_1lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	{
		.width = 1280, .height = 720, .fps_num = 806, .fps_den = 10,
		.vmax = 901,
		.config = &imx535_cfg_2lane_12bit_2376,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 4752 Mbps, 8-bit
	{
		.width = 1280, .height = 720, .fps_num = 1186, .fps_den = 10,
		.vmax = 913,
		.config = &imx535_cfg_1lane_8bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 4752 Mbps, 10-bit
	{
		.width = 1280, .height = 720, .fps_num = 962, .fps_den = 10,
		.vmax = 905,
		.config = &imx535_cfg_1lane_10bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
	// 1280x720 - 4752 Mbps, 12-bit
	{
		.width = 1280, .height = 720, .fps_num = 810, .fps_den = 10,
		.vmax = 901,
		.config = &imx535_cfg_1lane_12bit_4752,
		.reg_list = { .num_of_regs = ARRAY_SIZE(imx535_1280_720_regs), .regs = imx535_1280_720_regs },
	},
};

static inline struct imx535 *to_imx535(struct v4l2_subdev *_sd)
{
	return container_of(_sd, struct imx535, sd);
}

static int imx535_int_to_lane_idx(u32 lanes, enum imx535_lane_idx *lane_idx)
{
	switch (lanes) {
		case 1: *lane_idx = IMX535_LANE_IDX_1; break;
		case 2: *lane_idx = IMX535_LANE_IDX_2; break;
		case 4: *lane_idx = IMX535_LANE_IDX_4; break;
		case 8: *lane_idx = IMX535_LANE_IDX_8; break;
		default: return -EINVAL;
	}
	return 0;
}

static int imx535_int_to_bit_width(u32 bits, enum imx535_bit_width *bit_width)
{
	switch (bits) {
		case 8:  *bit_width = IMX535_BIT_WIDTH_8BIT;  break;
		case 10: *bit_width = IMX535_BIT_WIDTH_10BIT; break;
		case 12: *bit_width = IMX535_BIT_WIDTH_12BIT; break;
		default: return -EINVAL;
	}
	return 0;
}

static int imx535_int_to_slvs_ec_freq(u64 data_rate, enum imx535_slvs_ec_freq *slvs_ec_freq)
{
	switch (data_rate) {
		case 4752000000: *slvs_ec_freq = IMX535_SLVS_EC_FREQ_4_752_Gbps; break;
		case 2376000000: *slvs_ec_freq = IMX535_SLVS_EC_FREQ_2_376_Gbps; break;
		case 1188000000: *slvs_ec_freq = IMX535_SLVS_EC_FREQ_1_188_Gbps; break;
		default: return -EINVAL;
	}
	return 0;
}

static int imx535_bit_width_to_code(enum imx535_bit_width bit_width, u32 *code)
{
	switch (bit_width) {
		case IMX535_BIT_WIDTH_8BIT:
			*code = MEDIA_BUS_FMT_SRGGB8_1X8;
			break;
		case IMX535_BIT_WIDTH_10BIT:
			*code = MEDIA_BUS_FMT_SRGGB10_1X10;
			break;
		case IMX535_BIT_WIDTH_12BIT:
			*code = MEDIA_BUS_FMT_SRGGB12_1X12;
			break;
		default:
			return -EINVAL;
	}
	return 0;
}

/* Read registers up to 2 at a time */
// static int imx535_read_reg(struct imx535 *imx535, u16 reg, u32 len, u32 *val)
// {
// 	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
// 	struct i2c_msg msgs[2];
// 	u8 addr_buf[2] = { reg >> 8, reg & 0xff };
// 	u8 data_buf[4] = { 0, };
// 	int ret;

// 	if (len > 4)
// 		return -EINVAL;

// 	/* Write register address */
// 	msgs[0].addr = client->addr;
// 	msgs[0].flags = 0;
// 	msgs[0].len = ARRAY_SIZE(addr_buf);
// 	msgs[0].buf = addr_buf;

// 	/* Read data from register */
// 	msgs[1].addr = client->addr;
// 	msgs[1].flags = I2C_M_RD;
// 	msgs[1].len = len;
// 	msgs[1].buf = &data_buf[4 - len];

// 	ret = i2c_transfer(client->adapter, msgs, ARRAY_SIZE(msgs));
// 	if (ret != ARRAY_SIZE(msgs))
// 		return -EIO;

// 	*val = get_unaligned_le32(data_buf);

// 	return 0;
// }

/* Write registers up to 2 at a time */
static int imx535_write_reg(struct imx535 *imx535, u16 reg, u32 len, u32 val)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
	u8 buf[6];

	if (len > 4)
		return -EINVAL;

	put_unaligned_be16(reg, buf);
	put_unaligned_le32(val, buf + 2);
	if (i2c_master_send(client, buf, len + 2) != len + 2)
		return -EIO;

	return 0;
}

static int imx535_write_regs(struct imx535 *imx535,
			     const struct imx535_reg *regs, u32 len)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
	unsigned int i;
	int ret;

	for (i = 0; i < len; i++) {
		ret = imx535_write_reg(imx535, regs[i].address, 1, regs[i].val);
		if (ret) {
			dev_err_ratelimited(
				&client->dev,
				"Failed to write reg 0x%4.4x. error = %d\n",
				regs[i].address, ret);

			return ret;
		}
	}

	return 0;
}

static int imx535_write_common_regs(struct imx535 *imx535)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
	int ret;

	ret = imx535_write_regs(imx535, imx535_common_regs, ARRAY_SIZE(imx535_common_regs));
	if (ret) {
		dev_err(&client->dev, "%s failed to set common registers\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_ADBIT, IMX535_REG_VALUE_08BIT, IMX535_ADBIT_BASE | FIELD_PREP(IMX535_ADBIT_MASK, imx535->bit_width));
	if (ret) {
		dev_err(&client->dev, "%s failed to set AD bit width\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_ODBIT, IMX535_REG_VALUE_08BIT, FIELD_PREP(IMX535_ODBIT_MASK, imx535->bit_width));
	if (ret) {
		dev_err(&client->dev, "%s failed to set OD bit width\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_FREQ, IMX535_REG_VALUE_08BIT, imx535->slvs_ec_freq);
	if (ret) {
		dev_err(&client->dev, "%s failed to set SLVS-EC Frequency\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_3233, IMX535_REG_VALUE_08BIT, imx535_3233_vals[imx535->slvs_ec_freq]);
	if (ret) {
		dev_err(&client->dev, "%s failed to set Register 3233\n", __func__);
		return ret;
	}

	return 0;
}

static int imx535_write_pll_regs(struct imx535 *imx535)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);

	const struct imx535_lane_cfg *lane_cfg = &imx535_slvs_ec_lane_cfgs[imx535->lane_idx];
	const struct imx535_reg_list *slvs_ec_incksel_st_config = &slvs_ec_incksel_st_configs[imx535->inck_freq][imx535->slvs_ec_freq];
	const struct imx535_reg_list *slvs_ec_incksel_n_config = &slvs_ec_incksel_n_configs[imx535->inck_freq][imx535->slvs_ec_freq];
	const struct imx535_reg_list *slvs_ec_incksel_s_config = &slvs_ec_incksel_s_configs[imx535->inck_freq][imx535->slvs_ec_freq];
	const struct imx535_reg_list *slvs_ec_incksel_d_config = &slvs_ec_incksel_d_configs[imx535->inck_freq][imx535->slvs_ec_freq];

	int ret;

	ret = imx535_write_reg(imx535, IMX535_REG_LANESEL, IMX535_REG_VALUE_08BIT, lane_cfg->lanesel_regval);
	if (ret) {
		dev_err(&client->dev, "%s failed to set LANESEL\n", __func__);
		return ret;
	}

	ret = imx535_write_regs(imx535, slvs_ec_incksel_st_config->regs, slvs_ec_incksel_st_config->num_of_regs);
	if (ret) {
		dev_err(&client->dev, "%s failed to set INCKSEL_ST registers\n", __func__);
		return ret;
	}

	ret = imx535_write_regs(imx535, slvs_ec_incksel_n_config->regs, slvs_ec_incksel_n_config->num_of_regs);
	if (ret) {
		dev_err(&client->dev, "%s failed to set INCKSEL_N registers\n", __func__);
		return ret;
	}

	ret = imx535_write_regs(imx535, slvs_ec_incksel_s_config->regs, slvs_ec_incksel_s_config->num_of_regs);
	if (ret) {
		dev_err(&client->dev, "%s failed to set INCKSEL_S registers\n", __func__);
		return ret;
	}

	ret = imx535_write_regs(imx535, slvs_ec_incksel_d_config->regs, slvs_ec_incksel_d_config->num_of_regs);
	if (ret) {
		dev_err(&client->dev, "%s failed to set INCKSEL_D registers\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_3A0C, IMX535_REG_VALUE_08BIT, imx535_3a0c_vals[imx535->slvs_ec_freq]);
	if (ret) {
		dev_err(&client->dev, "%s failed to set Register 3A0C\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_4056, IMX535_REG_VALUE_08BIT, IMX535_4056_DEFAULT);
	if (ret) {
		dev_err(&client->dev, "%s failed to set Register 4056\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_4096, IMX535_REG_VALUE_08BIT, IMX535_4096_DEFAULT);
	if (ret) {
		dev_err(&client->dev, "%s failed to set Register 4096\n", __func__);
		return ret;
	}

	return 0;
}

static int imx535_write_frame_regs(struct imx535 *imx535)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
	u16 hmax = imx535_slvs_ec_hmax_vals[imx535->bit_width][imx535->lane_idx][imx535->slvs_ec_freq];
	u16 blklevel = imx535_blklevels_vals[imx535->bit_width];
	u32 vmax = imx535->cur_mode->vmax;
	dev_info(&client->dev, "VMAX: %d, HMAX: %d, BLKLEVEL: %d\n", vmax, hmax, blklevel);

	int ret;

	ret = imx535_write_reg(imx535, IMX535_REG_LLBLANK, IMX535_REG_VALUE_16BIT, IMX535_REG_LLBLANK_DEFAULT);
	if (ret) {
		dev_err(&client->dev, "%s failed to set LLBLANK\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_VINT_EN, IMX535_REG_VALUE_08BIT, IMX535_REG_VINT_EN_DEFAULT);
	if (ret) {
		dev_err(&client->dev, "%s failed to set VINT_EN\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_BLKLEVEL, IMX535_REG_VALUE_16BIT, blklevel);
	if (ret) {
		dev_err(&client->dev, "%s failed to set VINT_EN\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_HMAX, IMX535_REG_VALUE_16BIT, hmax);
	if (ret) {
		dev_err(&client->dev, "%s failed to set HMAX\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_VMAX, IMX535_REG_VALUE_24BIT, vmax);
	if (ret) {
		dev_err(&client->dev, "%s failed to set VMAX\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_GAIN_RTS, IMX535_REG_VALUE_08BIT, IMX535_GAIN_AT_CURR_FRAME);
	if (ret) {
		dev_err(&client->dev, "%s failed to set GAIN_RTS\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_GAIN, IMX535_REG_VALUE_16BIT, IMX535_GAIN_DEFAULT);
	if (ret) {
		dev_err(&client->dev, "%s failed to set GAIN\n", __func__);
		return ret;
	}

	ret = imx535_write_regs(imx535, imx535->cur_mode->reg_list.regs, imx535->cur_mode->reg_list.num_of_regs);
	if (ret) {
		dev_err(&client->dev, "%s failed to write frame registers\n", __func__);
		return ret;
	}

	return 0;
}

static int imx535_write_timing_regs(struct imx535 *imx535)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);

	u8 gmrwt = imx535_slvs_ec_gmrwt_vals[imx535->bit_width][imx535->lane_idx][imx535->slvs_ec_freq];
	u8 gmtwt = imx535_slvs_ec_gmtwt_vals[imx535->bit_width][imx535->lane_idx][imx535->slvs_ec_freq];
	u8 gsdly = imx535_slvs_ec_gsdly_vals[imx535->bit_width][imx535->lane_idx][imx535->slvs_ec_freq];
	dev_info(&client->dev, "GMRWT: %d, GMTWT: %d, GSDLY: %d\n", gmrwt, gmtwt, gsdly);

	int ret;

	ret = imx535_write_reg(imx535, IMX535_REG_GMRWT, IMX535_REG_VALUE_08BIT, gmrwt);
	if (ret) {
		dev_err(&client->dev, "%s failed to set GMRWT\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_GMTWT, IMX535_REG_VALUE_08BIT, gmtwt);
	if (ret) {
		dev_err(&client->dev, "%s failed to set GMTWT\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_GSDLY, IMX535_REG_VALUE_08BIT, gsdly);
	if (ret) {
		dev_err(&client->dev, "%s failed to set GSDLY\n", __func__);
		return ret;
	}

	return 0;
}

static int imx535_start_streaming(struct imx535 *imx535)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
	int ret;

	ret = imx535_write_regs(imx535, imx535_stop_operation_regs, ARRAY_SIZE(imx535_stop_operation_regs));
	if (ret) {
		dev_err(&client->dev, "%s failed to stop operation\n", __func__);
		return ret;
	}

	ret = imx535_write_common_regs(imx535);
	if (ret) {
		dev_err(&client->dev, "%s failed to write common registers\n", __func__);
		return ret;
	}

	ret = imx535_write_pll_regs(imx535);
	if (ret) {
		dev_err(&client->dev, "%s failed to write pll registers\n", __func__);
		return ret;
	}

	ret = imx535_write_frame_regs(imx535);
	if (ret) {
		dev_err(&client->dev, "%s failed to write frame registers\n", __func__);
		return ret;
	}

	ret = imx535_write_timing_regs(imx535);
	if (ret) {
		dev_err(&client->dev, "%s failed to write timing registers\n", __func__);
		return ret;
	}

	ret = imx535_write_reg(imx535, IMX535_REG_STANDBY, IMX535_REG_VALUE_08BIT, IMX535_NORMAL_OP);
	if (ret) {
		dev_err(&client->dev, "%s failed to write start operation registers\n", __func__);
		return ret;
	}

	msleep(1200);
	ret = imx535_write_reg(imx535, IMX535_REG_XMSTA, IMX535_REG_VALUE_08BIT, IMX535_MASTER_START);
	if (ret) {
		dev_err(&client->dev, "%s failed to write start operation registers\n", __func__);
		return ret;
	}

	return 0;
}

static int imx535_open(struct v4l2_subdev *sd, struct v4l2_subdev_fh *fh)
{
	struct imx535 *imx535 = to_imx535(sd);
	struct v4l2_mbus_framefmt *try_fmt =
		v4l2_subdev_state_get_format(fh->state, 0);

	/* Initialize try_fmt */
	try_fmt->width = imx535->available_modes[0].width;
	try_fmt->height = imx535->available_modes[0].height;
	try_fmt->code = imx535->mbus_code;
	try_fmt->field = V4L2_FIELD_NONE;

	return 0;
}

// static void imx535_adjust_exposure_range(struct imx535 *imx535)
// {
// 	int exposure_max, exposure_def;

// 	exposure_max = imx535->cur_mode->height + imx535->vblank->val;
// 	exposure_def = min(exposure_max, imx535->exposure->val);
// 	__v4l2_ctrl_modify_range(imx535->exposure, imx535->exposure->minimum,
// 				 exposure_max, imx535->exposure->step,
// 				 exposure_def);
// }

static int imx535_set_ctrl(struct v4l2_ctrl *ctrl)
{
	struct imx535 *imx535 =	container_of(ctrl->handler, struct imx535, ctrl_handler);
	int ret = 0;

	switch (ctrl->id) {
	case V4L2_CID_ANALOGUE_GAIN:
		ret = imx535_write_reg(imx535, IMX535_REG_GAIN,
				IMX535_REG_VALUE_16BIT, ctrl->val);
		break;
	// case V4L2_CID_EXPOSURE:
	// 	ret = imx535_write_reg(imx535, imx535_REG_EXPOSURE,
	// 			imx535_REG_VALUE_16BIT, ctrl->val);
	// 	break;
	// case imx535_CID_DIGITAL_GAIN_GR:
	// 	ret = imx535_write_reg(imx535, imx535_REG_GR_DIGITAL_GAIN,
	// 			imx535_REG_VALUE_16BIT, ctrl->val);
	// 	break;
	// case imx535_CID_DIGITAL_GAIN_R:
	// 	ret = imx535_write_reg(imx535, imx535_REG_R_DIGITAL_GAIN,
	// 			imx535_REG_VALUE_16BIT, ctrl->val);
	// 	break;
	// case imx535_CID_DIGITAL_GAIN_B:
	// 	ret = imx535_write_reg(imx535, imx535_REG_B_DIGITAL_GAIN,
	// 			imx535_REG_VALUE_16BIT, ctrl->val);
	// 	break;
	// case imx535_CID_DIGITAL_GAIN_GB:
	// 	ret = imx535_write_reg(imx535, imx535_REG_GB_DIGITAL_GAIN,
	// 			imx535_REG_VALUE_16BIT, ctrl->val);
	// 	break;
	// case V4L2_CID_VBLANK:
	// 	imx535_adjust_exposure_range(imx535);
	// 	ret = imx535_write_reg(imx535, imx535_REG_FRM_LENGTH_LINES,
	// 			imx535_REG_VALUE_16BIT,
	// 			imx535->cur_mode->height + ctrl->val);
	// 	break;
	default:
		struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
		dev_info(&client->dev, "ctrl(id:0x%x,val:0x%x) is not handled\n", ctrl->id, ctrl->val);
		ret = -EINVAL;
		break;
	}

	return ret;
}

static const struct v4l2_ctrl_ops imx535_ctrl_ops = {
	.s_ctrl = imx535_set_ctrl,
};

static int imx535_enum_mbus_code(struct v4l2_subdev *sd,
				  struct v4l2_subdev_state *sd_state,
				  struct v4l2_subdev_mbus_code_enum *code)
{
	struct imx535 *imx535 = to_imx535(sd);
	/* Only one bayer order(GRBG) is supported */
	if (code->index > 0)
		return -EINVAL;

	code->code = imx535->mbus_code;

	return 0;
}

static int imx535_enum_frame_size(struct v4l2_subdev *sd,
				  struct v4l2_subdev_state *sd_state,
				  struct v4l2_subdev_frame_size_enum *fse)
{
	struct imx535 *imx535 = to_imx535(sd);
	unsigned int index = 0;
	unsigned int i;

	if (fse->index >= imx535->num_available_modes)
		return -EINVAL;

	if (fse->code != imx535->mbus_code)
		return -EINVAL;

	for (i = 0; i < imx535->num_available_modes; i++) {
		// Check if this resolution has already been reported
		bool is_duplicate = false;
		for (unsigned int j = 0; j < i; j++) {
			if (imx535->available_modes[i].width == imx535->available_modes[j].width &&
				imx535->available_modes[i].height == imx535->available_modes[j].height) {
				is_duplicate = true;
				break;
			}
		}

		if (!is_duplicate) {
			// If this is the N-th unique resolution the user asked for
			if (index == fse->index) {
				fse->min_width = imx535->available_modes[i].width;
				fse->max_width = imx535->available_modes[i].width;
				fse->min_height = imx535->available_modes[i].height;
				fse->max_height = imx535->available_modes[i].height;
				return 0;
			}
			index++;
		}
	}

	return -EINVAL;
}

static void imx535_update_pad_format(const struct imx535_mode *mode, u32 mbus_code, struct v4l2_subdev_format *fmt)
{
	fmt->format.width = mode->width;
	fmt->format.height = mode->height;
	fmt->format.code = mbus_code;
	fmt->format.field = V4L2_FIELD_NONE;
}

static int __imx535_get_pad_format(struct imx535 *imx535,
				   struct v4l2_subdev_state *sd_state,
				   struct v4l2_subdev_format *fmt)
{
	if (fmt->which == V4L2_SUBDEV_FORMAT_TRY)
		fmt->format = *v4l2_subdev_state_get_format(sd_state,
							    fmt->pad);
	else
		imx535_update_pad_format(imx535->cur_mode, imx535->mbus_code, fmt);

	return 0;
}

static int imx535_get_pad_format(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *sd_state,
				 struct v4l2_subdev_format *fmt)
{
	struct imx535 *imx535 = to_imx535(sd);
	int ret;

	mutex_lock(&imx535->mutex);
	ret = __imx535_get_pad_format(imx535, sd_state, fmt);
	mutex_unlock(&imx535->mutex);

	return ret;
}

static void imx535_update_controls(struct imx535 *imx535,
				   const struct imx535_mode *mode)
{
	imx535->cur_mode = mode;

	// __v4l2_ctrl_s_ctrl(imx535->link_freq, mode->link_freq_index);

	// link_freq = link_freq_menu_items[mode->link_freq_index];
	// pixel_rate = link_freq_to_pixel_rate(link_freq, imx535->total_lanes);

	// /* Update limits and set FPS to default */
	// u32 vts = calculate_vts(link_freq, imx535->total_lanes, imx535->cur_mode->hts, imx535->cur_mode->fps);
	// vblank_def = vts - imx535->cur_mode->height;
	// vblank_min = vblank_def;

	// __v4l2_ctrl_modify_range(imx535->vblank, vblank_min, imx535_VTS_MAX - imx535->cur_mode->height, 1, vblank_def);
	// __v4l2_ctrl_s_ctrl(imx535->vblank, vblank_def);

	// h_blank = link_freq_configs[mode->link_freq_index].pixels_per_line - imx535->cur_mode->width;
	// __v4l2_ctrl_modify_range(imx535->hblank, h_blank, h_blank, 1, h_blank);

	// dev_info(&((struct i2c_client*)v4l2_get_subdevdata(&imx535->sd))->dev,
	// 	"Updated controls: vblank=%u, hblank=%u, pixel_rate=%lld, link_freq=%lld, fps=%u\n",
	// 	imx535->vblank->val, imx535->hblank->val, pixel_rate, link_freq, mode->fps);
}

static int imx535_set_pad_format(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *sd_state,
				 struct v4l2_subdev_format *fmt)
{
	struct imx535 *imx535 = to_imx535(sd);
	const struct imx535_mode *mode;
	struct v4l2_mbus_framefmt *framefmt;

	mutex_lock(&imx535->mutex);

	/* Only one raw bayer(GBRG) order is supported */
	fmt->format.code = imx535->mbus_code;

	mode = v4l2_find_nearest_size(imx535->available_modes,
		imx535->num_available_modes, width, height,
		fmt->format.width, fmt->format.height);

	imx535_update_pad_format(mode, imx535->mbus_code, fmt);

	if (fmt->which == V4L2_SUBDEV_FORMAT_TRY) {
		framefmt = v4l2_subdev_state_get_format(sd_state, fmt->pad);
		*framefmt = fmt->format;
	} else {
		imx535_update_controls(imx535, mode);
	}

	mutex_unlock(&imx535->mutex);

	return 0;
}

static int imx535_enum_frame_interval(struct v4l2_subdev *sd,
				      struct v4l2_subdev_state *sd_state,
				      struct v4l2_subdev_frame_interval_enum *fie)
{
	struct imx535 *imx535 = to_imx535(sd);
	unsigned int index = 0;
	unsigned int i;

	if (fie->index >= imx535->num_available_modes)
		return -EINVAL;

	if (fie->code != imx535->mbus_code)
		return -EINVAL;

	for (i = 0; i < imx535->num_available_modes; i++) {
		if (imx535->available_modes[i].width == fie->width &&
		    imx535->available_modes[i].height == fie->height) {

			if (index == fie->index) {
				fie->interval.numerator = imx535->available_modes[i].fps_den;
				fie->interval.denominator = imx535->available_modes[i].fps_num;
				return 0;
			}

			// Not the one we want yet (e.g. user asked for index 1, this is index 0)
			// Increment our local match counter and keep looking.
			index++;
		}
	}

	// the requested index was out of bounds
	return -EINVAL;
}

static int imx535_set_frame_interval(struct v4l2_subdev *sd,
				struct v4l2_subdev_state *sd_state,
				struct v4l2_subdev_frame_interval *fi)
{
	struct imx535 *imx535 = to_imx535(sd);
	const struct imx535_mode *best_mode = NULL;
	u64 best_diff = U64_MAX;
	u32 req_milli_fps;
	unsigned int i;

	mutex_lock(&imx535->mutex);

	if (fi->interval.numerator == 0)
		fi->interval.numerator = 1;

	// interval is seconds/frame, so FPS = denominator / numerator.
	// Scale to milli-fps to keep an integer-only comparison.
	req_milli_fps = div_u64((u64)fi->interval.denominator * 1000,
				fi->interval.numerator);

	// Iterate through modes to find same resolution but closest FPS
	for (i = 0; i < imx535->num_available_modes; i++) {
		const struct imx535_mode *mode = &imx535->available_modes[i];
		u32 mode_milli_fps;
		u64 diff;

		if (mode->width != imx535->cur_mode->width ||
		    mode->height != imx535->cur_mode->height)
			continue;

		mode_milli_fps = div_u64((u64)mode->fps_num * 1000, mode->fps_den);
		diff = abs_diff(mode_milli_fps, req_milli_fps);
		if (diff < best_diff) {
			best_diff = diff;
			best_mode = mode;
		}
	}

	if (best_mode) {
		// Update driver state to the new FPS mode
		imx535_update_controls(imx535, best_mode);

		// Return the actual FPS selected
		fi->interval.numerator = best_mode->fps_den;
		fi->interval.denominator = best_mode->fps_num;
	} else {
		// Should technically not happen if cur_mode is valid
		fi->interval.numerator = imx535->cur_mode->fps_den;
		fi->interval.denominator = imx535->cur_mode->fps_num;
	}

	mutex_unlock(&imx535->mutex);
	return 0;
}

static int imx535_get_frame_interval(struct v4l2_subdev *sd,
				struct v4l2_subdev_state *sd_state,
				struct v4l2_subdev_frame_interval *fi)
{
	struct imx535 *imx535 = to_imx535(sd);

	mutex_lock(&imx535->mutex);
	fi->interval.numerator = imx535->cur_mode->fps_den;
	fi->interval.denominator = imx535->cur_mode->fps_num;
	mutex_unlock(&imx535->mutex);

	return 0;
}

static int imx535_stop_streaming(struct imx535 *imx535)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
	int ret;

	/* set stream off register */
	ret = imx535_write_regs(imx535, imx535_stop_operation_regs, ARRAY_SIZE(imx535_stop_operation_regs));
	if (ret)
		dev_err(&client->dev, "%s failed to set stream\n", __func__);

	return 0;
}

static int imx535_set_stream(struct v4l2_subdev *sd, int enable)
{
	struct imx535 *imx535 = to_imx535(sd);
	int ret = 0;

	mutex_lock(&imx535->mutex);

	ret = enable ? imx535_start_streaming(imx535) : imx535_stop_streaming(imx535);

	mutex_unlock(&imx535->mutex);

	return ret;
}

static const struct v4l2_subdev_video_ops imx535_video_ops = {
	.s_stream = imx535_set_stream,
};

static const struct v4l2_subdev_pad_ops imx535_pad_ops = {
	.enum_mbus_code = imx535_enum_mbus_code,
	.get_fmt = imx535_get_pad_format,
	.set_fmt = imx535_set_pad_format,
	.enum_frame_size = imx535_enum_frame_size,
	.enum_frame_interval = imx535_enum_frame_interval,
	.get_frame_interval = imx535_get_frame_interval,
	.set_frame_interval = imx535_set_frame_interval,
};

static const struct v4l2_subdev_ops imx535_subdev_ops = {
	.video = &imx535_video_ops,
	.pad = &imx535_pad_ops,
};

static const struct v4l2_subdev_internal_ops imx535_internal_ops = {
	.open = imx535_open,
};

static int imx535_init_controls(struct imx535 *imx535)
{
	struct i2c_client *client = v4l2_get_subdevdata(&imx535->sd);
	struct v4l2_fwnode_device_properties props;
	struct v4l2_ctrl_handler *ctrl_hdlr;
	int ret;

	ctrl_hdlr = &imx535->ctrl_handler;
	ret = v4l2_ctrl_handler_init(ctrl_hdlr, 13);
	if (ret)
		return ret;

	mutex_init(&imx535->mutex);
	ctrl_hdlr->lock = &imx535->mutex;

	v4l2_ctrl_new_std(ctrl_hdlr, &imx535_ctrl_ops, V4L2_CID_ANALOGUE_GAIN,
				IMX535_GAIN_MIN, IMX535_GAIN_MAX,
				IMX535_GAIN_STEP, IMX535_GAIN_DEFAULT);

	if (ctrl_hdlr->error) {
		ret = ctrl_hdlr->error;
		dev_err(&client->dev, "%s control init failed (%d)\n",
				__func__, ret);
		goto error;
	}

	ret = v4l2_fwnode_device_parse(&client->dev, &props);
	if (ret)
		goto error;

	ret = v4l2_ctrl_new_fwnode_properties(ctrl_hdlr, &imx535_ctrl_ops,
					      &props);
	if (ret)
		goto error;

	imx535->sd.ctrl_handler = ctrl_hdlr;

	return 0;

error:
	v4l2_ctrl_handler_free(ctrl_hdlr);
	mutex_destroy(&imx535->mutex);

	return ret;
}

static void imx535_free_controls(struct imx535 *imx535)
{
	v4l2_ctrl_handler_free(imx535->sd.ctrl_handler);
	mutex_destroy(&imx535->mutex);
}

static int lsc_imx535_probe(struct i2c_client *client)
{
	struct imx535 *imx535;
    u32 inck_frequency;
    u32 total_lanes;
	u32 bit_width;
	u32 mbus_code;
	u64 slvs_ec_freq;
	int ret;

	dev_info(&client->dev, "IMX535 probe\n");

	imx535 = devm_kzalloc(&client->dev, sizeof(*imx535), GFP_KERNEL);
	if (!imx535)
		return -ENOMEM;

    ret = device_property_read_u32(&client->dev, "clock-frequency", &inck_frequency);
    if (ret) {
        dev_err(&client->dev, "missing 'clock-frequency' property\n");
        return ret;
    }

	if (inck_frequency != (IMX535_INPUT_CLOCK_FREQ_HZ)) {
		dev_err(&client->dev, "input clock frequency not supported\n");
		return -EINVAL;
	}

    ret = device_property_read_u32(&client->dev, "num-lanes", &total_lanes);
    if (ret) {
        dev_err(&client->dev, "missing 'num-lanes' property\n");
        return ret;
    }

    ret = device_property_read_u32(&client->dev, "bit-width", &bit_width);
    if (ret) {
        dev_err(&client->dev, "missing 'bit-width' property\n");
        return ret;
    }

    ret = device_property_read_u64(&client->dev, "data-rate", &slvs_ec_freq);
    if (ret) {
        dev_err(&client->dev, "missing 'data-rate' property\n");
        return ret;
    }

	imx535->inck_freq = IMX535_INCK_74_25_MHZ;

	imx535->total_lanes = total_lanes;
	ret = imx535_int_to_lane_idx(total_lanes, &imx535->lane_idx);
	if (ret) {
		dev_err(&client->dev, "total_lanes %u not supported\n", total_lanes);
		return ret;
	}

    ret = imx535_int_to_bit_width(bit_width, &imx535->bit_width);
    if (ret) {
        dev_err(&client->dev, "bit width %u not supported\n", bit_width);
        return ret;
    }

	ret = imx535_bit_width_to_code(imx535->bit_width, &mbus_code);
	if (ret)
		return ret;

	imx535->mbus_code = mbus_code;

	ret = imx535_int_to_slvs_ec_freq(slvs_ec_freq, &imx535->slvs_ec_freq);
	if (ret) {
		dev_err(&client->dev, "data rate %llu not supported\n", slvs_ec_freq);
		return ret;
	}

	const struct imx535_config dev_config = {
		.lane_idx = imx535->lane_idx,
		.slvs_ec_freq = imx535->slvs_ec_freq,
		.bit_width = imx535->bit_width,
		.inck_freq = imx535->inck_freq,
	};

	// Count available modes for this configuration
	imx535->num_available_modes = 0;
	for (unsigned int i = 0; i < ARRAY_SIZE(supported_modes); i++) {
		if (imx535_config_match(supported_modes[i].config, &dev_config))
			imx535->num_available_modes++;
	}
	dev_info(&client->dev, "num_available_modes: %u\n", imx535->num_available_modes);

	// Build filtered mode list
	struct imx535_mode *modes = devm_kcalloc(&client->dev,
		imx535->num_available_modes, sizeof(*modes), GFP_KERNEL);
	if (!modes)
		return -ENOMEM;

	unsigned int idx = 0;
	for (unsigned int i = 0; i < ARRAY_SIZE(supported_modes); i++) {
		if (imx535_config_match(supported_modes[i].config, &dev_config))
			modes[idx++] = supported_modes[i];
	}
	imx535->available_modes = modes;

	dev_info(&client->dev, "Configured for %u lanes, %u bit width, %llu data rate, %u modes available\n",
		imx535->total_lanes, bit_width, slvs_ec_freq, imx535->num_available_modes);

	v4l2_i2c_subdev_init(&imx535->sd, client, &imx535_subdev_ops);

	/* Set default mode to max resolution */
	imx535->cur_mode = &imx535->available_modes[0];

	ret = imx535_init_controls(imx535);
	if (ret)
		return ret;

	/* Initialize subdev */
	imx535->sd.internal_ops = &imx535_internal_ops;
	imx535->sd.flags |= V4L2_SUBDEV_FL_HAS_DEVNODE;
	imx535->sd.entity.function = MEDIA_ENT_F_CAM_SENSOR;

	/* Initialize source pad */
	imx535->pad.flags = MEDIA_PAD_FL_SOURCE;

	ret = media_entity_pads_init(&imx535->sd.entity, 1, &imx535->pad);
	if (ret)
		goto error_handler_free;

	ret = v4l2_subdev_init_finalize(&imx535->sd);
	if (ret)
		goto error_media_entity;

	return 0;

error_media_entity:
	media_entity_cleanup(&imx535->sd.entity);
error_handler_free:
	imx535_free_controls(imx535);

	return ret;
}

static void lsc_imx535_remove(struct i2c_client *client)
{
	struct v4l2_subdev *sd = i2c_get_clientdata(client);
	struct imx535 *imx535 = to_imx535(sd);

	v4l2_subdev_cleanup(&imx535->sd);
	media_entity_cleanup(&sd->entity);
	imx535_free_controls(imx535);
}

static const struct i2c_device_id lsc_imx535_id[] = {
	{ "lsc-imx535", 0 },
	{ /* sentinel */ }
};

static struct i2c_driver lsc_imx535_i2c_driver = {
	.driver = {
		.name = "lsc-imx535",
	},
	.probe = lsc_imx535_probe,
	.remove = lsc_imx535_remove,
	.id_table = lsc_imx535_id,
};

int lsc_imx535_init(void)
{
	return i2c_add_driver(&lsc_imx535_i2c_driver);
}

void lsc_imx535_exit(void)
{
	i2c_del_driver(&lsc_imx535_i2c_driver);
}
