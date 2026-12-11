# SLVS-EC to PCIe Reference Design

## Introduction

The CertusPro™-NX Scalable Low Voltage Signaling with Embedded Clock (SLVS-EC™) to Peripheral Component Interconnect Express (PCIe®) reference design demonstrates the functionality of transferring SLVS-EC sensor video data to a computer through PCIe with a direct memory access (DMA) engine. Built on the CertusPro‑NX Vision Board, this design includes Linux® operating system (OS) driver support. This reference design showcases the complete data path:capturing sensor data, transferring the data into computer memory through PCIe and DMA, and rendering the video on the computer screen through the provided software driver.

## Features

Key features of the SLVS-EC to PCIe reference design include:
- The Lattice SLVS-EC Receiver IP in this reference design is configured to support one lane up to 4752 Mbps, two lanes up to 2376 Mbps, or four lanes at 1188 Mbps (default) for a total link rate up to 4752 Mbps. The IP receives, processes, and converts incoming SLVS-EC video payload packets up to full sensor readout (4096 x 2992) into Unified Video Streaming Interface (UVSI) packets.
- The Lattice PCIe x4 IP provides a DMA engine to perform data transfer between the FPGA and the host PC through a PCIe Gen3x4 link. The IP is configured in DMA Bridge mode, providing an Advanced eXtensible Interface 4 (AXI4) interface that enables camera control from the host PC.
- The Video Crop IP trims the vertical optical black lines output by the image sensor before active pixel lines; these lines are allocated for black level calibration and noise reduction algorithms that are not implemented by the reference design.
- The Lattice Debayer IP extracts the R, G, and B components from the pixel data output by the image sensor, converting the RAW8 data format into full RGB components. For details, refer to the \<IP Installation Path>/latticesemi_custom_ip_debayer_1.4.0.03/doc/IP_Design_Notes.pdf.
- The Lattice Color Correction Matrix IP performs pixel data correction by adjusting the gain of the R, G, and B components and compensates for color channel crosstalk. For details, refer to the \<IP Installation Path>/latticesemi_custom_ip_ccm_1.3.1.03/doc/IP_Design_Notes.pdf.
- The Lattice Automatic White Balance IP automatically compensates for illumination temperature-based color differences in the Bayer domain, such that white appears white. For details, refer to the \<IP Installation Path>/latticesemi_custom_ip_awb_1.4.0.03/doc/IP_Design_Notes.pdf.
- The Unified Video to PCIe bridge maps UVSI packets to PCIe DMA Advanced eXtensible Interface-Stream (AXI4-S) packets.

## Getting started

Refer to the Reference Design User Guide in the [docs](docs) folder for more information.

## Project and Executables
| Directory                                            | Description                                                  |
|:-----------------------------------------------------|:-------------------------------------------------------------|
| [slvs_ec_to_pcie.rdf](fpga_lfcpnx/radiant/slvs_ec_to_pcie.rdf)                           | Lattice Radiant project file for reference design            |
| [slvs_ec_to_pcie.sbx](fpga_lfcpnx/radiant/propelbld_slvs_ec_to_pcie/slvs_ec_to_pcie.sbx)  | Lattice Propel Builder project file for reference design     |
| [slvs_ec_to_pcie_impl_1.bit](fpga_lfcpnx/precompiled_file/slvs_ec_to_pcie_impl_1.bit)    | Precompiled bit file (IP Evaluation) to run reference design on the hardware |


## File Directory
```
<RD02261_slvs-ec_to_pcie>
├── docs                                (Documentation and Reference Design User Guide)
├── fpga_lfcpnx                         (Project files used in this design for device CPNX)
│   ├── precompiled_file                (Precompile bitstream for this design)
│   └── radiant                         (Radiant and Propel Buidler project materials for this design)
│       ├── propelbld_slvs_ec_to_pcie   (Propel Builder project materials for this design)
│       ├── src
│       │   └── constraints
│       └── verification
└── misc                                (Non-FPGA related files)
    ├── custom_ip                       (Lattice IP Packagers for custom IPs)
    └── software                        (Software Application and Driver)
        └── lsc_pcie_video_bridge
```

## Linux Environment
| Item   | Version            |
|--------|--------------------|
| OS     | Ubuntu 22.04.5 LTS |
| Kernel | 6.8.0-138-generic  |

## Known Issues



## Resources
[Lattice Semiconductor Support Center](https://www.latticesemi.com/support)