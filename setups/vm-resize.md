# Manual VM Root Disk Resize (LVM + XFS)

Follow these steps to expand the VM's root (`/`) filesystem after increasing its virtual disk size.

Commands are explicitly marked as **HOST** or **VM GUEST** to avoid running them in the wrong environment.

## Step 1. Increase the virtual disk size

**[HOST — Run on the physical VM host]**

Increase the QCOW2 disk image size by 20 GB:

```bash
sudo qemu-img resize /path/to/vm.qcow2 +20G
```

Replace `/path/to/vm.qcow2` with the actual path to the VM disk image.

## Step 2. Reboot the VM

**[VM GUEST — Run inside the VM]**

```bash
sudo reboot
```

Wait for the VM to boot back up.

## Step 3. Identify the root PV partition and LV

**[VM GUEST — Run inside the VM]**

Identify the device mounted at `/`:

```bash
findmnt -no SOURCE /
```

Inspect the disk and partition layout:

```bash
lsblk
```

Identify:

- **PV partition:** The partition backing the root LVM volume (e.g. `/dev/vda3`).
- **LV path:** The logical volume mounted at `/`.

List logical volumes:

```bash
sudo lvdisplay
```

Find the `LV Path` matching the root source reported by `findmnt`.

Example values:

```text
PV partition: /dev/vda3
LV path:      /dev/mapper/systemVG-LVRoot
```

**Verify both paths before proceeding.**

## Step 4. Check current disk sizes

**[VM GUEST — Run inside the VM]**

```bash
lsblk
```

Confirm that the virtual disk reflects the increased size.

## Step 5. Resize the physical volume (PV)

**[VM GUEST — Run inside the VM]**

Replace `/dev/vda3` with your identified PV partition:

```bash
sudo pvresize /dev/vda3
```

Verify the updated PV and volume group sizes:

```bash
sudo pvs
sudo vgs
```

## Step 6. Inspect the logical volume

**[VM GUEST — Run inside the VM]**

```bash
sudo lvdisplay
```

Verify that the root logical volume is correct.

## Step 7. Extend the logical volume (LV)

**[VM GUEST — Run inside the VM]**

Replace the example path with your actual root LV path:

```bash
sudo lvextend -l +100%FREE /dev/mapper/systemVG-LVRoot
```

This allocates all remaining free space in the volume group to the root logical volume.

Verify:

```bash
sudo lvs
```

## Step 8. Expand the XFS filesystem

**[VM GUEST — Run inside the VM]**

```bash
sudo xfs_growfs /
```

Verify the new filesystem capacity:

```bash
df -h /
```

## Step 9. Final verification

**[VM GUEST — Run inside the VM]**

```bash
lsblk
```

Confirm that the root filesystem has the expected increased capacity.

---

## Important Notes

- This procedure assumes LVM with an XFS root filesystem.
- If the partition itself has not expanded to fill the larger virtual disk, expand the partition first before running `pvresize`.
- Double-check the PV and LV paths before executing modification commands.
- `+100%FREE` uses all currently available free space in the volume group.
- Always verify the filesystem type with `findmnt -no FSTYPE /` before using `xfs_growfs`.
