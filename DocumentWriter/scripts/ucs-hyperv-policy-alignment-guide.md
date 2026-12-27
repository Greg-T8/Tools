<!-- -----------------------------------------------------------------------
  Document: UCS-to-Hyper-V Policy Alignment Guide
  Description: Maps Cisco UCS Intersight policy settings to Hyper-V
               failover cluster requirements. Provides two NIC architecture
               cases, witness type selection, and OS-side validation
               commands for UCS engineers building host policies.
  Context: Hyper-V Migration — Cisco UCS Policy Alignment (Goose Creek ISD)
  Author: Greg Tate
  Date: 4/13/2026
  Confidentiality: This document was developed specifically for
    Goose Creek ISD. The concepts and methodologies contained herein are
    proprietary to Quisitive Technology Solutions Inc. Duplication,
    reproduction or disclosure of information in this document without the
    express, written permission of Quisitive is prohibited.
------------------------------------------------------------------------ -->

# UCS-to-Hyper-V Policy Alignment Guide

**Cisco UCS Intersight Policy Guidance for Hyper-V Failover Cluster Hosts**\
*Goose Creek ISD — Hyper-V Migration*

---

## Table of Contents

1. [Introduction & Purpose](#1-introduction--purpose)
2. [NIC Architecture: Case 1 vs Case 2](#2-nic-architecture-case-1-vs-case-2)
3. [vNIC Naming & Mapping](#3-vnic-naming--mapping)
4. [Compute & Storage Policies](#4-compute--storage-policies)
5. [LAN Policies](#5-lan-policies)
6. [SAN Policies](#6-san-policies)
7. [Cluster Witness Type Selection](#7-cluster-witness-type-selection)
8. [OS-Side Validation Commands](#8-os-side-validation-commands)
9. [Consolidated Recommendation Matrix](#9-consolidated-recommendation-matrix)

---

## 1. Introduction & Purpose

This document provides guidance for Cisco UCS engineers constructing Intersight policies that will host a **Windows Server 2025 Datacenter** Hyper-V failover cluster for Goose Creek ISD. It maps every relevant UCS policy setting to its Hyper-V OS-level counterpart, explains *why* each value matters in a Hyper-V context, and includes PowerShell commands that Windows administrators can use to verify OS-side alignment.

### Scope

- **Two NIC architecture cases** — a converged Interconnect design (Case 1) and a fully dedicated design (Case 2) — so the client can choose the topology that best fits their performance and resilience requirements.
- **Compute & Storage, LAN, and SAN** policy areas from the Cisco UCS Policy Evaluation.
- **Cluster witness** selection guidance (disk, file share, and Azure cloud witness).
- **OS-side validation commands** grouped by category for post-deployment verification.

### Source Documents

| Document | Description |
|---|---|
| Cisco UCS Policy Evaluation — Hyper-V Migration for Goose Creek ISD (PDF) | Current Intersight policy values and recommended changes |
| Hyper-V Failover Cluster Lab Guide | End-to-end cluster build guide covering SET switches, NIC tuning, QoS, CSV, Live Migration, and quorum |

### Audience

Cisco UCS engineers responsible for creating or modifying Intersight server profile templates, vNIC policies, Ethernet adapter policies, Fibre Channel adapter policies, and QoS classes. Windows Server administrators will use the validation commands in Section 8 to confirm OS-side alignment after host deployment.

---

## 2. NIC Architecture: Case 1 vs Case 2

Two NIC architecture cases are presented below. Both cases use **Switch Embedded Teaming (SET)**, the recommended and fully supported NIC teaming approach for Windows Server 2025 Hyper-V hosts.

### 2.1 Case 1 — Converged Interconnect (6 NICs / 3 SET Switches)

This topology uses **six physical NICs** organized into three SET-based virtual switches. Cluster Heartbeat and Live Migration traffic share the **Interconnect** vSwitch, with bandwidth isolation enforced through host vNIC QoS weights.

| SET vSwitch | Member NICs | Traffic Types | MTU | UCS QoS Tier | Bandwidth Mode |
|---|---|---|---|---|---|
| `Mgmt` | pNIC-Mgmt-1, pNIC-Mgmt-2 | Host management, DNS, domain traffic | 1500 | Silver | None |
| `Interconnect` | pNIC-Interconnect-1, pNIC-Interconnect-2 | Cluster Heartbeat + Live Migration (converged) | 9000 | Platinum | Weight |
| `Compute` | pNIC-Compute-1, pNIC-Compute-2 | VM guest network traffic | 1500 | Gold | None |

**Host vNICs on the Interconnect vSwitch:**

| Host vNIC | Traffic Type | QoS Weight | IP Subnet |
|---|---|---|---|
| `vEthernet (InterConnect - Cluster Heartbeat)` | Cluster heartbeat | 10 | 10.10.10.0/24 |
| `vEthernet (InterConnect - Live Migration)` | Live Migration + CSV | 50 | 10.10.20.0/24 |

```mermaid
%%{init: {
  "theme": "base",
  "themeVariables": {
    "background": "#F5F5F5",
    "primaryColor": "#E8E8E8",
    "primaryTextColor": "#333333",
    "primaryBorderColor": "#999999",
    "lineColor": "#666666",
    "clusterBkg": "#FAFAFA",
    "clusterBorder": "#CCCCCC",
    "edgeLabelBackground": "#F5F5F5",
    "fontFamily": "Segoe UI, Roboto, Arial, sans-serif",
    "fontSize": "14px"
  }
}}%%
graph LR
    subgraph HOST1["Case 1: Converged Interconnect (6 NICs / 3 SET)"]
        subgraph M1["Mgmt vSwitch"]
            M1A["pNIC-Mgmt-1"]
            M1B["pNIC-Mgmt-2"]
            M1V["vEthernet (Mgmt - Host Management)\nMTU 1500"]
        end

        subgraph I1["Interconnect vSwitch"]
            I1A["pNIC-Interconnect-1"]
            I1B["pNIC-Interconnect-2"]
            I1HB["vEthernet (InterConnect - Cluster Heartbeat)\nWeight 10\n10.10.10.0/24"]
            I1LM["vEthernet (InterConnect - Live Migration)\nWeight 50\n10.10.20.0/24"]
        end

        subgraph C1["Compute vSwitch"]
            C1A["pNIC-Compute-1"]
            C1B["pNIC-Compute-2"]
            C1N["No host vNIC\n-AllowManagementOS false"]
        end
    end

    AD1["AD / DNS / Mgmt Network"]
    HB1["Cluster Heartbeat"]
    LM1["Live Migration"]
    VM1["VM Guest Networks"]

    M1V --> AD1
    I1HB --> HB1
    I1LM --> LM1
    C1A --> VM1
    C1B --> VM1

    classDef compute fill:#DCC8EB,stroke:#7B4FA0,color:#2D1045,stroke-width:1.5px;
    classDef network fill:#C2E6CE,stroke:#3D8B57,color:#102B18,stroke-width:1.5px;
    classDef storage fill:#FDE0B8,stroke:#C07A1A,color:#2A1800,stroke-width:1.5px;
    classDef governance fill:#D5D5D5,stroke:#6B6B6B,color:#1A1A1A,stroke-width:1.5px;

    class M1A,M1B,I1A,I1B,C1A,C1B network;
    class M1V,I1HB governance;
    class I1LM,LM1,HB1 storage;
    class C1N,C1,HOST1 governance;
    class VM1 compute;
    class AD1 network;
```

> **Storage path note**: CSV traffic is **not** carried on this Ethernet Interconnect design. In this environment, CSV I/O traverses the SAN fabric through virtual HBA adapters.

> **Note**: The weight ratio (10 : 50) guarantees the Cluster Heartbeat vNIC receives at minimum ~16.7 % of congested egress bandwidth, which is more than sufficient for heartbeat traffic. Live Migration traffic receives the remaining capacity.

**DMZ option**: If DMZ-isolated VM traffic is required, add a host vNIC on the Compute vSwitch with a dedicated VLAN, or provision a separate SET switch using two additional NICs (see Section 3 for naming).

### 2.2 Case 2 — Fully Dedicated (8 NICs / 4 SET Switches)

This topology uses **eight physical NICs** organized into four SET-based virtual switches. Each traffic type has its own dedicated switch fabric path, eliminating bandwidth contention between traffic classes.

| SET vSwitch | Member NICs | Traffic Type | MTU | UCS QoS Tier | Bandwidth Mode |
|---|---|---|---|---|---|
| `Mgmt` | pNIC-Mgmt-1, pNIC-Mgmt-2 | Host management, DNS, domain traffic | 1500 | Silver | None |
| `LiveMigration` | pNIC-LiveMig-1, pNIC-LiveMig-2 | Live Migration + CSV traffic | 9000 | Platinum | None |
| `ClusterHB` | pNIC-ClusterHB-1, pNIC-ClusterHB-2 | Cluster heartbeat | 1500 | Silver | None |
| `Compute` | pNIC-Compute-1, pNIC-Compute-2 | VM guest network traffic | 1500 | Gold | None |

**Host vNICs:**

| Host vNIC | Traffic Type | IP Subnet |
|---|---|---|
| `vEthernet (Mgmt - Host Management)` | Host management | 192.168.148.0/24 |
| `vEthernet (LiveMigration)` | Live Migration + CSV | 10.10.20.0/24 |
| `vEthernet (ClusterHB)` | Cluster heartbeat | 10.10.10.0/24 |

```mermaid
%%{init: {
  "theme": "base",
  "themeVariables": {
    "background": "#F5F5F5",
    "primaryColor": "#E8E8E8",
    "primaryTextColor": "#333333",
    "primaryBorderColor": "#999999",
    "lineColor": "#666666",
    "clusterBkg": "#FAFAFA",
    "clusterBorder": "#CCCCCC",
    "edgeLabelBackground": "#F5F5F5",
    "fontFamily": "Segoe UI, Roboto, Arial, sans-serif",
    "fontSize": "14px"
  }
}}%%
graph LR
    subgraph HOST2["Case 2: Dedicated LiveMigration + ClusterHB (8 NICs / 4 SET)"]
        subgraph M2["Mgmt vSwitch"]
            M2A["pNIC-Mgmt-1"]
            M2B["pNIC-Mgmt-2"]
            M2V["vEthernet (Mgmt - Host Management)\nMTU 1500"]
        end

        subgraph L2["LiveMigration vSwitch"]
            L2A["pNIC-LiveMig-1"]
            L2B["pNIC-LiveMig-2"]
            L2V["vEthernet (LiveMigration)\n10.10.20.0/24\nMTU 9000"]
        end

        subgraph H2["ClusterHB vSwitch"]
            H2A["pNIC-ClusterHB-1"]
            H2B["pNIC-ClusterHB-2"]
            H2V["vEthernet (ClusterHB)\n10.10.10.0/24\nMTU 1500"]
        end

        subgraph C2["Compute vSwitch"]
            C2A["pNIC-Compute-1"]
            C2B["pNIC-Compute-2"]
            C2N["No host vNIC\n-AllowManagementOS false"]
        end
    end

    AD2["AD / DNS / Mgmt Network"]
    LM2["Live Migration"]
    HB2["Cluster Heartbeat"]
    VM2["VM Guest Networks"]

    M2V --> AD2
    L2V --> LM2
    H2V --> HB2
    C2A --> VM2
    C2B --> VM2

    classDef compute fill:#DCC8EB,stroke:#7B4FA0,color:#2D1045,stroke-width:1.5px;
    classDef network fill:#C2E6CE,stroke:#3D8B57,color:#102B18,stroke-width:1.5px;
    classDef storage fill:#FDE0B8,stroke:#C07A1A,color:#2A1800,stroke-width:1.5px;
    classDef governance fill:#D5D5D5,stroke:#6B6B6B,color:#1A1A1A,stroke-width:1.5px;

    class M2A,M2B,L2A,L2B,H2A,H2B,C2A,C2B network;
    class M2V,H2V governance;
    class L2V,LM2,HB2 storage;
    class C2N,C2,HOST2 governance;
    class VM2 compute;
    class AD2 network;
```

> **Storage path note**: CSV traffic is **not** carried on the `LiveMigration` Ethernet vSwitch. CSV I/O traverses the SAN fabric through virtual HBA adapters.

> **Note**: The Compute vSwitch is created with `-AllowManagementOS $false` (no host vNIC) to isolate guest traffic from the host management plane.

**6-NIC variant**: If only six NIC ports are available, the Cluster Heartbeat SET switch can be reduced to a single pair shared with another traffic type, or the existing FT port slots (see Section 3) can be repurposed for the fourth SET switch. This trades physical redundancy for traffic isolation.

### 2.3 Why Case 2 Avoids the Converged Live Migration Storm

In Case 1, Cluster Heartbeat and Live Migration share the **Interconnect** vSwitch. Under normal operation, QoS weights prevent starvation. However, during extreme inbound migration events — such as a rolling cluster OS upgrade, a node failure triggering automatic VM failover, or a manual drain of multiple nodes — the converged design can be overwhelmed:

1. **Bandwidth saturation**: Each Live Migration stream at MTU 9000 can fill approximately 10–20 Gbps of throughput depending on VM memory pressure and compression. When five or more VMs are live-migrated *to the same host simultaneously*, even a 2 × 25 Gbps SET team can be saturated.

2. **Heartbeat starvation risk**: Although QoS weights guarantee a minimum share of congested bandwidth, the Cluster Heartbeat traffic competes for the *same physical uplinks and UCS fabric path*. Under sustained saturation, heartbeat latency can spike beyond the cluster's `SameSubnetThreshold` tolerance (default: 10 missed heartbeats × 1-second interval), causing the Failover Clustering service to mark the receiving node as down.

3. **Cascading failure**: A false node-down event triggers *additional* VM failover to surviving nodes, amplifying the migration storm and potentially causing a second node to appear down.

**Case 2 eliminates this risk** by placing Cluster Heartbeat on a physically separate SET switch with its own dedicated UCS vNICs and fabric pinning. No amount of Live Migration traffic on the `LiveMigration` switch can affect the `ClusterHB` switch because they use different physical uplinks and different UCS fabric interconnect paths.

| Failure Scenario | Case 1 (Converged) | Case 2 (Dedicated) |
|---|---|---|
| 5+ concurrent inbound Live Migrations | Heartbeat may be starved despite QoS weights; risk of false node-down | Heartbeat traffic is unaffected; separate fabric path |
| Rolling OS upgrade (drain + migrate) | Elevated risk during the drain phase when all VMs move to remaining nodes | No risk; heartbeat isolated |
| Single node failure + automatic failover | VMs fail over to surviving nodes, increasing inbound migration load on shared Interconnect | VM failover uses `LiveMigration` switch; heartbeat on `ClusterHB` is isolated |

### 2.4 Case Comparison Summary

| Attribute | Case 1 — Converged | Case 2 — Dedicated |
|---|---|---|
| NICs per host | 6 | 8 (or 6 with reduced redundancy) |
| SET switches | 3 | 4 |
| UCS vNIC policies | 6 vNICs (3 pairs) | 8 vNICs (4 pairs) |
| Bandwidth contention risk | Moderate — mitigated by QoS weights | None — traffic physically isolated |
| Heartbeat isolation | Logical (QoS weight) | Physical (dedicated switch + fabric path) |
| Live Migration storm resilience | Lower — depends on QoS and burst headroom | Higher — heartbeat unaffected by migration traffic |
| Configuration complexity | Lower | Moderate |
| UCS port/fabric utilization | Lower | Higher |
| Recommended for | Environments with lighter VM density or controlled migration schedules | Environments with high VM density, frequent rolling upgrades, or strict HA requirements |

---

## 3. vNIC Naming & Mapping

The current UCS LAN Connectivity Policy uses VMware-prefixed vNIC names. The table below maps each existing vNIC to its Hyper-V replacement name for both architecture cases. These names align with the naming conventions used in the Hyper-V Failover Cluster Lab Guide.

### 3.1 vNIC Mapping Table

| Current VMware Name | Hyper-V Name (Case 1) | Hyper-V Name (Case 2) | Traffic Type | Notes |
|---|---|---|---|---|
| `vmwareMgmtA` | `pNIC-Mgmt-1` | `pNIC-Mgmt-1` | Host management | Fabric A |
| `vmwareMgmtB` | `pNIC-Mgmt-2` | `pNIC-Mgmt-2` | Host management | Fabric B |
| `vmwarevMotionA` | `pNIC-Interconnect-1` | `pNIC-LiveMig-1` | Live Migration (+ Cluster HB in Case 1) | Fabric A |
| `vmwarevMotionB` | `pNIC-Interconnect-2` | `pNIC-LiveMig-2` | Live Migration (+ Cluster HB in Case 1) | Fabric B |
| `vmwareDataA` | `pNIC-Compute-1` | `pNIC-Compute-1` | VM guest traffic | Fabric A |
| `vmwareDataB` | `pNIC-Compute-2` | `pNIC-Compute-2` | VM guest traffic | Fabric B |
| `vmwareFTA` | — | `pNIC-ClusterHB-1` | *Removed (Case 1)* / Cluster HB (Case 2) | See note below |
| `vmwareFTB` | — | `pNIC-ClusterHB-2` | *Removed (Case 1)* / Cluster HB (Case 2) | See note below |
| `vmwareDataA-dmz` | `pNIC-Compute-DMZ-1` | `pNIC-Compute-DMZ-1` | DMZ VM traffic (if needed) | Fabric A; optional |
| `vmwareDataB-dmz` | `pNIC-Compute-DMZ-2` | `pNIC-Compute-DMZ-2` | DMZ VM traffic (if needed) | Fabric B; optional |

### 3.2 VMware Fault Tolerance vNICs — Removed

> **Important**: The `vmwareFTA` and `vmwareFTB` vNICs supported VMware Fault Tolerance (FT), which maintains a real-time shadow copy of a running VM on a secondary host. **Hyper-V has no equivalent feature.** Hyper-V achieves VM high availability through failover clustering (automatic VM restart on a surviving node) rather than real-time state replication.
>
> - **Case 1**: Remove `vmwareFTA` and `vmwareFTB` from the UCS server profile template entirely. No replacement is needed.
> - **Case 2**: Repurpose the FT port slots for the dedicated Cluster Heartbeat vNICs (`pNIC-ClusterHB-1`, `pNIC-ClusterHB-2`). This avoids adding new physical ports and reuses existing fabric capacity.

### 3.3 DMZ vNICs

If DMZ-isolated VM traffic is required, two options exist:

1. **VLAN isolation on the Compute vSwitch** — Add a host vNIC or VM network adapter on the existing `Compute` SET switch, tagged with a dedicated DMZ VLAN. This requires no additional physical NICs.
2. **Dedicated DMZ SET switch** — Provision `pNIC-Compute-DMZ-1` and `pNIC-Compute-DMZ-2` as a fifth SET switch. This provides physical isolation but requires two additional NICs per host.

The choice depends on DMZ traffic volume, security requirements, and available NIC ports.

---

## 4. Compute & Storage Policies

These policies define boot behavior and local storage configuration. Because both reference hardware-specific slot mappings, maintain separate policies for M5 and M6 server platforms.

### 4.1 Boot Order Policy

| Setting | Recommended Value | Hyper-V OS Alignment |
|---|---|---|
| Configured Boot Mode | UEFI | Required for Windows Server 2025 and Secure Boot |
| Enable Secure Boot | On | Validates boot components; required for VBS/HVCI if enabled |
| Local Disk Boot Device | Enabled | Standard for locally installed Hyper-V hosts |
| Device Name | Windows_OS | Clear identification of the OS boot device |
| Boot Device Type | Local Disk | Standard configuration |
| Slot | MSTOR-RAID (M6) / FMEZZ1-SAS (M5) | **Verify** slot matches actual server hardware — incorrect mapping causes boot failures or UEFI shell loops |
| Bootloader Description | Windows Boot Manager | Default Windows boot entry used by UEFI firmware |
| Bootloader Name | Windows | Standard naming |
| Bootloader Path | `\EFI\Microsoft\Boot\bootmgfw.efi` | Correct UEFI path for Windows Server boot manager |
| Virtual Media | **Disable after deployment** | Prevents accidental boot from mounted ISO during normal operation |
| Virtual Media Type | kvm-mapped-dvd | Keep if used for maintenance; required only for remote installation or recovery |

### 4.2 Storage Policy

| Setting | Recommended Value | Hyper-V OS Alignment |
|---|---|---|
| Use JBOD drives for Virtual Drive creation | On | Allows flexible virtual disk creation |
| Unused Disks State | **Unconfigured Good** | Ensures unused drives are ready for future RAID or virtual drive creation |
| Default Drive State | Unconfigured Good | Standard state for drives awaiting configuration |
| Secure JBOD Disk Slots | Configure if security policies require it | Prevents unauthorized drive removal or replacement |
| M.2 RAID Configuration | On | Required for mirrored boot drives on UCS servers |
| Virtual Drive Name | MstorBootVd | Clear identification of the OS boot RAID volume |
| Slot of the M.2 RAID controller | MSTOR-RAID-1 (MSTOR-RAID) | **Verify** matches installed RAID controller hardware |
| Global Hot Spares | Configure if using multi-drive RAID groups | Allows automatic rebuild on disk failure |
| RAID Level | **RAID1** | Provides boot volume redundancy for Hyper-V hosts |
| Drive Group Type | **Mirror** | Standard configuration for OS boot disks |
| Dedicated Hot Spares | Optional | Improves recovery speed if boot drive redundancy is critical |
| Disk Slot Range | Set based on installed drives | Defines which physical drives participate in the RAID group |
| Secure Drive Group | Optional | Enables encryption if hardware security policies require it |
| MRAID/RAID Single Drive RAID0 Configuration | Off | Prevents accidental single-drive RAID configurations |
| Hybrid Slot Configuration | Off | Not required unless mixing drive interface types |
| Controller Attached NVMe Slots | Configure if NVMe drives are used | Enables NVMe-based storage pools |
| Direct Attached NVMe Slots | Configure if present | Allows use of NVMe drives directly connected to the CPU |

---

## 5. LAN Policies

This section maps UCS LAN policy settings to Hyper-V host networking requirements. Each subsection includes the UCS policy setting, the recommended value, and the corresponding OS-side configuration.

### 5.1 LAN Connectivity Policy

#### 5.1.1 vNIC-to-vSwitch Mapping

**Case 1 — Converged Interconnect:**

| UCS vNIC | OS Adapter Name | SET vSwitch | Host vNIC(s) Created |
|---|---|---|---|
| `pNIC-Mgmt-1`, `pNIC-Mgmt-2` | Mapped by driver | `Mgmt` | `vEthernet (Mgmt - Host Management)` |
| `pNIC-Interconnect-1`, `pNIC-Interconnect-2` | Mapped by driver | `Interconnect` | `vEthernet (InterConnect - Cluster Heartbeat)`, `vEthernet (InterConnect - Live Migration)` |
| `pNIC-Compute-1`, `pNIC-Compute-2` | Mapped by driver | `Compute` | None (`-AllowManagementOS $false`) |

**Case 2 — Fully Dedicated:**

| UCS vNIC | OS Adapter Name | SET vSwitch | Host vNIC(s) Created |
|---|---|---|---|
| `pNIC-Mgmt-1`, `pNIC-Mgmt-2` | Mapped by driver | `Mgmt` | `vEthernet (Mgmt - Host Management)` |
| `pNIC-LiveMig-1`, `pNIC-LiveMig-2` | Mapped by driver | `LiveMigration` | `vEthernet (LiveMigration)` |
| `pNIC-ClusterHB-1`, `pNIC-ClusterHB-2` | Mapped by driver | `ClusterHB` | `vEthernet (ClusterHB)` |
| `pNIC-Compute-1`, `pNIC-Compute-2` | Mapped by driver | `Compute` | None (`-AllowManagementOS $false`) |

#### 5.1.2 VMQ Settings

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Enable Virtual Machine Queues | No | **Enable** | Required for efficient packet steering to VM vNICs. OS: `Set-NetAdapterVmq -Enabled $true` |
| Enable Virtual Machine Multi-Queue | No | **Enable** (if supported) | Improves throughput for high-traffic VMs by allowing multiple queues per VM. OS: `Set-NetAdapterAdvancedProperty` — Virtual Machine Multi-Queue |
| Number of Interrupts | 16 | Keep | Adequate for distributing VMQ processing across host CPUs |
| Number of Sub vNICs | 64 | Keep | Sufficient internal queue resources for multiple VMs |
| Number of Virtual Machine Queues | 4 | **Increase to 8–16** | More queues enable better parallelism for multi-core hosts. OS: `Set-NetAdapterVmq -MaxProcessors 16` |
| VMMQ Adapter Policy | — | **Use VMMQ / Adaptive policy** | Allows dynamic distribution of queues under load |

### 5.2 Ethernet Adapter Policy

#### 5.2.1 Feature Toggles

| UCS Setting | Recommended | Hyper-V OS Alignment |
|---|---|---|
| Virtual Extensible LAN | Off | Overlay offload not needed for standard Hyper-V deployments |
| NVGRE | Off | Only required for Hyper-V SDN (Software Defined Networking) |
| Accelerated Receive Flow Steering | **Enable** | Dynamically steers flows to the optimal CPU, improving cache locality. OS: `Set-NetAdapterAdvancedProperty -DisplayName "Accelerated Receive Flow Steering"` |
| Precision Time Protocol | Off | Rarely required |
| Advanced Filter | Off | Hyper-V handles filtering at the vSwitch level |
| Interrupt Scaling | **Enable** | Distributes NIC interrupts across CPU cores proportionally to load. OS: `Set-NetAdapterAdvancedProperty -DisplayName "Interrupt Scaling"` |
| GENEVE Offload | Off | Not used in typical Hyper-V networking |
| EtherChannel Pinning | Off | Redundancy handled by SET (HyperVPort load balancing) |

#### 5.2.2 RoCE Settings

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Enable RDMA over Converged Ethernet (RoCE) | Off | **Keep Disabled** | RDMA requires end-to-end DCB/PFC/QoS configuration. Leave disabled unless the Hyper-V cluster will use SMB Direct for storage or Live Migration |

#### 5.2.3 Interrupt Settings

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Interrupts | 1024 | Keep | Good for multi-core scaling |
| Interrupt Mode | MSI-X | Keep | Best modern interrupt method — verified via `Get-NetAdapterHardwareInfo` |
| Interrupt Timer (µs) | 125 | **Reduce to 75–100** | Better latency balance for cluster heartbeat and VM traffic |
| Coalescing Type | Min | **Adaptive** (if available) | Dynamic tuning under load — matches OS `Set-NetAdapterAdvancedProperty -DisplayName "Interrupt Moderation" -DisplayValue "Adaptive"` |

#### 5.2.4 Receive Settings

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Receive Queue Count | 16 | Keep (or increase to CPU-aligned value) | Enables RSS parallelism across CPU cores. 16 is appropriate for most Hyper-V hosts |
| Receive Ring Size | 512 | **Increase to 1024** (or 2048 if supported) | Larger receive buffers reduce packet drops during bursts and improve VM traffic stability. OS: Advanced Property — Receive Buffers |

#### 5.2.5 Transmit Settings

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Transmit Queue Count | 16 | Keep | Adequate parallel transmit processing across CPU cores |
| Transmit Ring Size | 256 | **Increase to 512–1024** | Larger transmit buffers improve burst handling and reduce packet drops under heavy Live Migration traffic. OS: Advanced Property — Transmit Buffers |

#### 5.2.6 Completion Settings

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Completion Queue Count | 32 | Keep | Sufficient parallel processing for completed NIC operations |
| Completion Ring Size | 1 | **Increase to 64–128** | Larger completion buffers improve handling of burst traffic and reduce completion queue overflow. OS: Advanced Property — Completion Queue Size |
| Uplink Failback Timeout (seconds) | 5 | **Increase to 10–15** | Prevents rapid link flapping and stabilizes failback in redundant UCS uplink environments |

#### 5.2.7 TCP Offload Settings

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Enable Tx Checksum Offload | On | Keep Enabled | OS: `Set-NetAdapterChecksumOffload -TcpIPv4 RxTxEnabled` |
| Enable Rx Checksum Offload | On | Keep Enabled | Offloads checksum validation to hardware |
| Enable Large Send Offload | On | Keep Enabled | Allows NIC to segment large buffers, improving live migration and CSV throughput. OS: `Enable-NetAdapterLso` |
| Enable Large Receive Offload | On | **Disable** | **Critical for Hyper-V hosts.** LRO causes packet coalescing issues with the Hyper-V virtual switch and can cause dropped frames or packet corruption. Microsoft explicitly recommends disabling LRO on Hyper-V hosts. OS: `Set-NetAdapterAdvancedProperty -DisplayName "Large Receive Offload" -DisplayValue "Disabled"` |

#### 5.2.8 Receive Side Scaling (RSS)

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Enable Receive Side Scaling | On | Keep Enabled | Required to distribute network processing across multiple CPU cores. OS: `Set-NetAdapterRss -Enabled $true -Profile Closest` |
| Enable IPv4 Hash | On | Keep Enabled | Enables efficient hashing for IPv4 traffic distribution |
| Enable IPv6 Extensions Hash | Off | Keep Disabled | Rarely needed; adds overhead |
| Enable IPv6 Hash | On | Keep Enabled | Allows RSS distribution for IPv6 traffic |
| Enable TCP and IPv4 Hash | On | Keep Enabled | Critical for distributing most VM traffic workloads |
| Enable TCP and IPv6 Extensions Hash | Off | Keep Disabled | Minimal benefit in most deployments |
| Enable TCP and IPv6 Hash | On | Keep Enabled | Ensures IPv6 TCP traffic is distributed across CPUs |
| Enable UDP and IPv4 Hash | Off | **Enable** | Improves distribution of UDP workloads such as cluster heartbeat traffic and monitoring |
| Enable UDP and IPv6 Hash | Off | **Enable** | Provides better CPU distribution for IPv6 UDP traffic |

### 5.3 Ethernet Control Policy

| UCS Setting | Current | Recommended | Hyper-V OS Alignment |
|---|---|---|---|
| Enable CDP | On | Keep Enabled | Useful for Cisco fabric visibility and troubleshooting |
| MAC Register Mode | Only Native VLAN | Keep | Prevents unnecessary MAC learning across multiple VLANs |
| Action on Uplink Fail | Link Down | Keep | Ensures the OS detects link failure quickly and fails over correctly. This propagates UCS fabric link loss to the host OS for SET team failover |
| MAC Security — Forge | Allow | Keep | Required for virtualization — multiple MACs appear behind a vNIC (VM MAC addresses behind the host pNIC) |
| LLDP — Enable Transmit | Off | **Enable** | Allows the server to advertise its presence to the upstream switch. Useful for network topology discovery alongside CDP |
| LLDP — Enable Receive | Off | **Enable** | Enables discovery of switch information and topology mapping |

### 5.4 System QoS Policy

The current UCS System QoS defines five traffic classes with only **Platinum** and **Best Effort** active. Jumbo frames (MTU 9000) are enabled for both active classes.

#### 5.4.1 Traffic-to-QoS Mapping

**Case 1 — Converged Interconnect:**

| Traffic Type | SET vSwitch | UCS QoS Tier | MTU | Notes |
|---|---|---|---|---|
| Live Migration + CSV | Interconnect | Platinum | 9000 | QoS weight 50 on the Live Migration host vNIC |
| Cluster Heartbeat | Interconnect | Platinum | 9000 | QoS weight 10 — shares the same Platinum class but with lower bandwidth priority |
| VM guest traffic | Compute | Gold | 1500 | Enable Gold QoS class if not already active |
| Host management | Mgmt | Silver | 1500 | Enable Silver QoS class; low bandwidth, latency-sensitive |

**Case 2 — Fully Dedicated:**

| Traffic Type | SET vSwitch | UCS QoS Tier | MTU | Notes |
|---|---|---|---|---|
| Live Migration + CSV | LiveMigration | Platinum | 9000 | Dedicated switch — no QoS weight needed |
| Cluster Heartbeat | ClusterHB | Silver | 1500 | Dedicated switch — low bandwidth, latency-sensitive; standard MTU avoids jumbo frame issues |
| VM guest traffic | Compute | Gold | 1500 | or 9000 depending on workload |
| Host management | Mgmt | Silver | 1500 | Low bandwidth, latency-sensitive |

#### 5.4.2 Current System QoS Settings

| Setting | Current | Recommended | Notes |
|---|---|---|---|
| MTU (Bytes) | 9000 | Keep (for Platinum class) | Jumbo frames improve throughput for Live Migration and CSV traffic |
| Rate Limit (Mbps) | 0 | Keep | Unlimited — avoids unnecessary throttling |
| Class of Service | 0 | Keep (unless using UCS QoS classes) | Default behavior is appropriate when QoS is handled by upstream UCS policies |
| Burst | 10240 | Keep | Allows temporary traffic bursts without throttling |
| Priority | Platinum | Keep | Ensures traffic maps to the highest QoS class |
| Enable Trust Host CoS | Off | Keep Disabled | Prevents the host OS from overriding UCS QoS policy |

#### 5.4.3 Jumbo Frames Caution

> **Warning**: Jumbo frames (MTU 9000) on the Interconnect / LiveMigration switch can cause performance degradation or unexpected behavior when communicating with endpoints that use standard 1500-MTU networks. Symptoms include:
>
> - Sluggish or broken RDP sessions
> - WinRM connectivity timeouts
> - Monitoring agent communication failures
>
> **Mitigation**:
>
> - The **Management** vSwitch must remain at **MTU 1500** — do not enable jumbo frames on management traffic.
> - In **Case 2**, the **ClusterHB** vSwitch uses **MTU 1500** by default, avoiding this issue entirely for heartbeat traffic.
> - Ensure the UCS vNIC policy, Ethernet QoS policy, and all upstream switch ports are configured end-to-end for MTU 9000 on the Interconnect/LiveMigration fabric path.

---

## 6. SAN Policies

These settings affect Fibre Channel connectivity, error recovery, and I/O throughput for Hyper-V hosts using shared SAN storage. Some values are storage-vendor-dependent — consult the SAN array vendor's best-practice guide for tuning recommendations specific to the installed storage platform.

### 6.1 Fibre Channel Adapter Policy

#### 6.1.1 Error Recovery

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| FCP Error Recovery | Off | **Enable** | Improves recovery behavior for transient Fibre Channel errors (recommended for SAN environments) |
| Port Down Timeout (ms) | 10000 | Keep | Reasonable delay before declaring port failure |
| Link Down Timeout (ms) | 30000 | Keep | Prevents premature link failure detection during transient disruptions |
| I/O Retry Timeout (seconds) | 5 | **Increase to 10** | Allows additional time for SAN path recovery before failing I/O |
| Port Down I/O Retry (ms) | 30 | **Set to 1000–2000** (if configurable) | Provides controlled retry interval during port recovery events |

#### 6.1.2 Error Detection

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| Error Detection Timeout | 2000 | Keep | Fast detection of FC path or device errors without being overly sensitive |

#### 6.1.3 Resource Allocation

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| Resource Allocation Timeout | 10000 | Keep | Sufficient time for SAN resource allocation without premature failures |

#### 6.1.4 FLOGI / PLOGI

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| FLOGI Retries | 8 | Keep | Sufficient retry attempts for FC login during transient conditions |
| FLOGI Timeout (ms) | 4000 | Keep | Balances responsiveness with stability during fabric login |
| PLOGI Retries | 8 | Keep | Adequate retries for session login with storage targets |
| PLOGI Timeout (ms) | 20000 | Keep | Sufficient time for storage target response during login |

#### 6.1.5 Interrupt

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| Interrupt Mode | MSI-X | Keep | Modern interrupt mechanism for multi-core performance |

#### 6.1.6 I/O Throttle

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| I/O Throttle Count | 256 | Keep | Balanced control of outstanding I/O without queue saturation |

#### 6.1.7 LUN and Queue Tuning

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| Maximum LUNs Per Target | 256 | Keep | Supports large SAN environments |
| LUN Queue Depth | 20 | **Increase to 32–64** | Higher queue depth improves parallel I/O throughput for virtualization workloads. Consult storage vendor for optimal value |
| SCSI I/O Queues | 1 | **Increase to 2–4** (if supported) | Multiple queues allow parallel I/O processing across CPU cores |
| SCSI I/O Ring Size | 512 | Keep | Sufficient buffering for typical SAN workloads |

#### 6.1.8 FC Buffering

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| Receive Ring Size | 64 | **Increase to 256–512** | Larger receive buffers reduce packet drops during burst traffic and high I/O workloads |
| Transmit Ring Size | 64 | **Increase to 256–512** | Larger transmit buffers improve throughput and reduce packet loss during bursts |

### 6.2 Fibre Channel QoS Policy

No changes recommended. Current values are appropriate for the Hyper-V migration.

| Setting | Current | Recommended | Reason |
|---|---|---|---|
| Rate Limit (Mbps) | 0 | Keep | Unlimited throughput — SAN traffic is not artificially throttled |
| Maximum Data Field Size (Bytes) | 2048 | Keep | Standard FC frame payload size compatible with most SAN arrays |
| Class of Service | 3 | Keep | Appropriate FC QoS class for storage traffic prioritization |
| Burst | 10240 | Keep | Allows short bursts of storage traffic without throttling |
| Priority | FC | Keep | Ensures traffic maps to the FC priority class in the UCS fabric |

---

## 7. Cluster Witness Type Selection

A failover cluster requires a **witness resource** to maintain quorum when nodes fail. The witness provides an additional vote to prevent split-brain scenarios. Three witness types are available; the appropriate choice depends on the storage infrastructure, network topology, and availability requirements.

### 7.1 Disk Witness

A small shared disk (as little as 512 MB, typically 1–5 GB) accessible to all cluster nodes via shared storage (SAN, iSCSI, or shared VHDX in a lab).

| Attribute | Detail |
|---|---|
| **When to use** | Shared storage (SAN/iSCSI) is available and all nodes have direct access to a common LUN |
| **Pros** | Simplest to configure; fastest quorum vote (local I/O); no external dependencies |
| **Cons** | Requires shared storage infrastructure; not usable across sites unless the SAN is stretched; single point of failure if the shared storage path fails |
| **UCS relevance** | Ensure the vHBA/FC policy provides reliable SAN connectivity. The witness disk uses the same FC fabric path as CSV/data LUNs |
| **Configuration** | `Set-ClusterQuorum -DiskWitness "Cluster Disk N"` |

### 7.2 File Share Witness

An SMB file share hosted on a highly available file server (or Scale-Out File Server cluster) accessible to all cluster nodes.

| Attribute | Detail |
|---|---|
| **When to use** | No shared disk is available (e.g., Storage Spaces Direct), or the cluster needs a witness that is independent of the shared storage subsystem |
| **Pros** | No shared LUN required; works with Scale-Out File Server (SOFS) for high availability; suitable for multi-site deployments with a routable file share |
| **Cons** | Depends on file server availability — if the file server is in the same failure domain as the cluster nodes, the benefit is reduced; requires SMB connectivity from all nodes |
| **UCS relevance** | Ensure the management vNIC has SMB connectivity (TCP 445) to the file server. If the file server is on a separate network segment, verify routing from the management VLAN |
| **Configuration** | `Set-ClusterQuorum -FileShareWitness "\\fileserver\WitnessShare"` |

### 7.3 Cloud Witness (Azure)

An Azure Storage Account blob used as an arbitrator. Each cluster node writes a heartbeat blob; the cluster with the most recent blob timestamp wins the quorum vote.

| Attribute | Detail |
|---|---|
| **When to use** | Cluster nodes span multiple sites; no local witness infrastructure is available; Azure connectivity exists from all nodes |
| **Pros** | No local infrastructure required; automatic geo-redundancy via Azure Storage (LRS or GRS); ideal for stretched clusters, disaster recovery configurations, or edge deployments |
| **Cons** | Requires an Azure subscription and a storage account; depends on outbound internet connectivity (HTTPS 443 to Azure Storage endpoints); adds an external dependency |
| **UCS relevance** | Ensure the **management vNIC** has outbound HTTPS (port 443) access to Azure Storage endpoints (`*.blob.core.windows.net`). If the environment uses a proxy or firewall, add the appropriate allow rules |
| **Configuration** | `Set-ClusterQuorum -CloudWitness -AccountName "storageaccount" -AccessKey "key"` |

### 7.4 Witness Type Decision Matrix

| Scenario | Recommended Witness | Rationale |
|---|---|---|
| Single site, SAN/iSCSI shared storage available | **Disk Witness** | Lowest latency, no external dependencies, leverages existing SAN infrastructure |
| Single site, no shared storage (Storage Spaces Direct) | **File Share Witness** (on SOFS or domain controller) | No shared LUN needed; SOFS provides HA for the witness share |
| Multi-site / stretched cluster | **Cloud Witness** (Azure) | Site-independent — survives the loss of either site without depending on local infrastructure |
| Disaster recovery site with Azure connectivity | **Cloud Witness** (Azure) | No local witness infrastructure needed at the DR site |
| Air-gapped environment / no internet | **File Share Witness** | Only viable option when Azure is not reachable and no shared disk exists |
| **Goose Creek ISD (SAN environment)** | **Disk Witness** (primary recommendation) | SAN infrastructure is already in place; all nodes share FC access to storage. Use a small dedicated LUN (1–5 GB) separate from CSV data volumes |

> **Best Practice**: Regardless of witness type, the witness resource should be independent of the primary data storage path. For a disk witness, use a small dedicated LUN rather than a partition on a CSV data disk. For a file share witness, host the share on infrastructure outside the Hyper-V cluster (e.g., the domain controller or a separate file server).

---

## 8. OS-Side Validation Commands

The following PowerShell commands can be used by Windows administrators to verify that OS-side settings align with the UCS policy recommendations in this guide. Run these commands on each cluster node after host deployment.

### 8.1 SET vSwitch Verification

```powershell
# Verify SET switches and bandwidth mode
Get-VMSwitch |
    Select-Object Name, SwitchType, EmbeddedTeamingEnabled, BandwidthReservationMode |
    Format-Table -AutoSize

# Verify SET team members per switch
Get-VMSwitch | ForEach-Object {
    Write-Host "`n=== $($_.Name) ===" -ForegroundColor Cyan
    Get-VMSwitchTeam -Name $_.Name | Select-Object -Property *
}

# Verify host vNICs and QoS weights
Get-VMNetworkAdapter -ManagementOS |
    Select-Object Name, SwitchName, @{N='Weight'; E={$_.BandwidthSetting.MinimumBandwidthWeight}} |
    Format-Table -AutoSize
```

### 8.2 VMQ / VMMQ / RSS Status

```powershell
# Verify VMQ status (physical hosts only)
Get-NetAdapterVmq -Name "pNIC-*" -ErrorAction SilentlyContinue |
    Select-Object Name, Enabled, BaseProcessorNumber, MaxProcessors |
    Format-Table -AutoSize

# Verify RSS state and profile
Get-NetAdapterRss -Name "pNIC-*" -ErrorAction SilentlyContinue |
    Select-Object Name, Enabled, Profile, NumberOfReceiveQueues |
    Format-Table -AutoSize

# Verify VMMQ (Virtual Machine Multi-Queue)
Get-NetAdapterAdvancedProperty -Name "pNIC-*" -DisplayName "*Multi-Queue*" -ErrorAction SilentlyContinue |
    Select-Object Name, DisplayName, DisplayValue |
    Format-Table -AutoSize
```

### 8.3 Ring Buffer and Queue Sizes

```powershell
# Verify receive and transmit buffer sizes
Get-NetAdapterAdvancedProperty -Name "pNIC-*" -DisplayName "Receive Buffers", "Transmit Buffers", "Completion Queue Size" -ErrorAction SilentlyContinue |
    Select-Object Name, DisplayName, DisplayValue |
    Format-Table -AutoSize
```

### 8.4 Offload Settings

```powershell
# Verify checksum offload
Get-NetAdapterChecksumOffload -Name "pNIC-*" -ErrorAction SilentlyContinue |
    Select-Object Name, IpIPv4Enabled, TcpIPv4Enabled, TcpIPv6Enabled, UdpIPv4Enabled, UdpIPv6Enabled |
    Format-Table -AutoSize

# Verify Large Send Offload (LSO) — should be enabled
Get-NetAdapterLso -Name "pNIC-*" -ErrorAction SilentlyContinue |
    Select-Object Name, IPv4Enabled, IPv6Enabled |
    Format-Table -AutoSize

# Verify Large Receive Offload (LRO) — should be DISABLED on Hyper-V hosts
Get-NetAdapterAdvancedProperty -Name "pNIC-*" -DisplayName "*Large Receive Offload*" -ErrorAction SilentlyContinue |
    Select-Object Name, DisplayName, DisplayValue |
    Format-Table -AutoSize
```

### 8.5 Interrupt Moderation

```powershell
# Verify interrupt moderation mode
Get-NetAdapterAdvancedProperty -Name "pNIC-*" -DisplayName "Interrupt Moderation" -ErrorAction SilentlyContinue |
    Select-Object Name, DisplayName, DisplayValue |
    Format-Table -AutoSize

# Verify interrupt scaling
Get-NetAdapterAdvancedProperty -Name "pNIC-*" -DisplayName "Interrupt Scaling" -ErrorAction SilentlyContinue |
    Select-Object Name, DisplayName, DisplayValue |
    Format-Table -AutoSize
```

### 8.6 Jumbo Frames / MTU

```powershell
# Verify MTU on InterConnect / LiveMigration host vNICs (should be 9000 / 9014)
Get-NetAdapterAdvancedProperty -Name "vEthernet (InterConnect*)", "vEthernet (LiveMigration*)" `
    -DisplayName "Jumbo Packet" -ErrorAction SilentlyContinue |
    Select-Object Name, DisplayName, DisplayValue |
    Format-Table -AutoSize

# Verify MTU on Management vNIC (should be 1500)
Get-NetAdapter -Name "vEthernet (Mgmt*)" |
    Select-Object Name, MtuSize |
    Format-Table -AutoSize
```

### 8.7 Live Migration Network Configuration

```powershell
# Verify Live Migration is enabled
Get-VMHost | Select-Object VirtualMachineMigrationEnabled, MaximumVirtualMachineMigrations

# Verify Live Migration networks
Get-VMMigrationNetwork | Format-Table Subnet, Priority -AutoSize

# Verify Live Migration authentication and transport
Get-VMHost | Select-Object VirtualMachineMigrationAuthenticationType, VirtualMachineMigrationPerformanceOption
```

### 8.8 CSV and Quorum Status

```powershell
# Verify Cluster Shared Volumes
Get-ClusterSharedVolume |
    Select-Object Name, State, OwnerNode |
    Format-Table -AutoSize

# Verify quorum configuration
Get-ClusterQuorum |
    Select-Object Cluster, QuorumResource, QuorumType

# Verify cluster network roles
Get-ClusterNetwork |
    Select-Object Name, State, Role, Address |
    Format-Table -AutoSize
```

---

## 9. Consolidated Recommendation Matrix

This matrix consolidates all recommended changes from the UCS Policy Evaluation, organized by policy area. The **Case 1** and **Case 2** columns indicate whether the change applies to each architecture case. The **OS Validation** column provides the PowerShell command or property to verify alignment.

### 9.1 Compute & Storage Policies

| # | Setting | Current | Recommended | Case 1 | Case 2 | OS Validation |
|---|---|---|---|---|---|---|
| 1 | Separate policies for M5 vs M6 | — | Maintain separate Boot Order + Storage policies | Yes | Yes | N/A — UCS-side only |
| 2 | Boot Order — Slot mapping | MSTOR-RAID / FMEZZ1-SAS | Verify matches server hardware | Yes | Yes | `bcdedit /enum firmware` |
| 3 | Boot Order — Virtual Media | Enabled | Disable after deployment | Yes | Yes | N/A — UCS-side only |
| 4 | Storage — Unused Disks State | No Change | Unconfigured Good | Yes | Yes | N/A — UCS-side only |
| 5 | Storage — Secure JBOD Disk Slots | — | Configure if required | Yes | Yes | N/A — UCS-side only |
| 6 | Storage — M.2 RAID controller slot | MSTOR-RAID-1 | Verify matches hardware | Yes | Yes | `Get-PhysicalDisk` |
| 7 | Storage — Global Hot Spares | — | Configure if multi-drive RAID | Yes | Yes | N/A — UCS-side only |
| 8 | Storage — RAID Level | — | RAID1 for OS boot | Yes | Yes | `Get-VirtualDisk` |
| 9 | Storage — Disk Slot Range | — | Set per installed drives | Yes | Yes | N/A — UCS-side only |
| 10 | Storage — Controller Attached NVMe | — | Configure if NVMe present | Yes | Yes | `Get-PhysicalDisk \| Where MediaType -eq SSD` |
| 11 | Storage — Direct Attached NVMe | — | Configure if present | Yes | Yes | `Get-PhysicalDisk` |

### 9.2 LAN Policies

| # | Setting | Current | Recommended | Case 1 | Case 2 | OS Validation |
|---|---|---|---|---|---|---|
| 12 | VMQ — Enable | No | Enable | Yes | Yes | `Get-NetAdapterVmq` |
| 13 | VMMQ — Enable | No | Enable (if supported) | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "*Multi-Queue*"` |
| 14 | VM Queues — Count | 4 | Increase to 8–16 | Yes | Yes | `Get-NetAdapterVmq \| Select MaxProcessors` |
| 15 | VMMQ Adapter Policy | — | VMMQ / Adaptive | Yes | Yes | N/A — UCS-side only |
| 16 | ARFS — Enable | Off | Enable | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "*Receive Flow*"` |
| 17 | Interrupt Scaling — Enable | Off | Enable | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "Interrupt Scaling"` |
| 18 | Interrupt Timer | 125 µs | Reduce to 75–100 | Yes | Yes | N/A — firmware/driver level |
| 19 | Coalescing Type | Min | Adaptive | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "Interrupt Moderation"` |
| 20 | Receive Queue Count | 16 | Keep or increase | Yes | Yes | `Get-NetAdapterRss \| Select NumberOfReceiveQueues` |
| 21 | Receive Ring Size | 512 | 1024 (or 2048) | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "Receive Buffers"` |
| 22 | Transmit Ring Size | 256 | 512–1024 | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "Transmit Buffers"` |
| 23 | Completion Ring Size | 1 | 64–128 | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "Completion Queue Size"` |
| 24 | Uplink Failback Timeout | 5s | 10–15s | Yes | Yes | N/A — UCS-side only |
| 25 | LRO — Disable | On | **Disable** | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "*Large Receive*"` |
| 26 | UDP and IPv4 Hash | Off | Enable | Yes | Yes | `Get-NetAdapterRss` (check UDP hash flags) |
| 27 | UDP and IPv6 Hash | Off | Enable | Yes | Yes | `Get-NetAdapterRss` (check UDP hash flags) |
| 28 | LLDP Transmit | Off | Enable | Yes | Yes | N/A — UCS-side only |
| 29 | LLDP Receive | Off | Enable | Yes | Yes | N/A — UCS-side only |
| 30 | System QoS — Jumbo frames | 9000 | Keep (Platinum); use 1500 for Mgmt | Yes | Yes | `Get-NetAdapterAdvancedProperty -DisplayName "Jumbo Packet"` |

### 9.3 SAN Policies

| # | Setting | Current | Recommended | Case 1 | Case 2 | OS Validation |
|---|---|---|---|---|---|---|
| 32 | FCP Error Recovery | Off | Enable | Yes | Yes | N/A — firmware/UCS-side |
| 33 | I/O Retry Timeout | 5s | 10s | Yes | Yes | N/A — firmware/UCS-side |
| 34 | Port Down I/O Retry | 30 ms | 1000–2000 ms | Yes | Yes | N/A — firmware/UCS-side |
| 35 | LUN Queue Depth | 20 | 32–64 | Yes | Yes | `Get-Disk \| Select FriendlyName, QueueDepth` (if exposed) |
| 36 | FC Receive Ring Size | 64 | 256–512 | Yes | Yes | N/A — firmware/UCS-side |
| 37 | FC Transmit Ring Size | 64 | 256–512 | Yes | Yes | N/A — firmware/UCS-side |
| 38 | SCSI I/O Queues | 1 | 2–4 | Yes | Yes | N/A — firmware/UCS-side |

> **Note**: Item 31 from the original UCS Policy Evaluation (System QoS jumbo frames caution) is informational and captured in Section 5.4.3 above. It is not a discrete policy change.

---

## Appendix A — Network ATC Alternative

Windows Server 2025 includes **Network ATC** (Advanced Topology Configuration), which can automate much of the OS-side networking configuration described in this guide — including SET vSwitch creation, host vNIC provisioning, RDMA/QoS/DCB settings, and advanced adapter tuning — using a declarative, intent-based approach.

If the Goose Creek ISD environment prefers automated OS-side configuration over manual PowerShell scripts, refer to the **Network ATC Implementation Guide** for details on deploying network intents that align with the UCS policy recommendations in this document.

> **Note**: Network ATC manages the *OS-side* configuration only. All UCS Intersight policies (vNIC templates, Ethernet adapter policies, FC adapter policies, and QoS classes) must still be configured as described in this guide. Network ATC replaces the manual PowerShell steps in Sections 8.1–8.7, not the UCS policy settings themselves.
