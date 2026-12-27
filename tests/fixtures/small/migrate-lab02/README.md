# migrate-lab02 fixtures

`*.lsblk-P` are the partition lists of four lab guests on which `lamboot-migrate verify`, run as root, reported the critical finding "No ESP partition found" although an ESP was mounted at `/boot/efi`.

Each file is `lsblk -nPpo NAME,TYPE,PARTTYPE,PKNAME` rebuilt from the guest's captured `gt-lsblk.out` (Arch, Ubuntu, Fedora 45 and Fedora 43): the same names and partition type GUIDs, reordered into key="value" form. Loop devices of the Ubuntu guest are kept. Only the columns the tool reads were converted.
