// SPDX-License-Identifier: GPL-2.0
/*
 * Export the kernel-internal symbols that the KernelSU v3.3.2 LKM links
 * against.  GKI kernels export these for vendor modules; the LineageOS
 * MT6789 5.10 tree does not.  Only the addresses are exported, the real
 * definitions stay where they are.
 */
#include <linux/export.h>

#define KSU_EXPORT_FN(name) \
	extern char name[]; \
	EXPORT_SYMBOL(name)

/* functions */
KSU_EXPORT_FN(__arm64_sys_close);
KSU_EXPORT_FN(__arm64_sys_setns);
KSU_EXPORT_FN(__arm64_sys_unshare);
KSU_EXPORT_FN(__flush_dcache_area);
KSU_EXPORT_FN(__hashtab_insert);
KSU_EXPORT_FN(__set_fixmap);
KSU_EXPORT_FN(alloc_uid);
KSU_EXPORT_FN(avc_has_perm);
KSU_EXPORT_FN(avc_ss_reset);
KSU_EXPORT_FN(avtab_alloc);
KSU_EXPORT_FN(avtab_destroy);
KSU_EXPORT_FN(avtab_insert_nonunique);
KSU_EXPORT_FN(avtab_search_node);
KSU_EXPORT_FN(avtab_search_node_next);
KSU_EXPORT_FN(change_pid);
KSU_EXPORT_FN(cond_compute_av);
KSU_EXPORT_FN(copy_to_kernel_nofault);
KSU_EXPORT_FN(current_is_single_threaded);
KSU_EXPORT_FN(ebitmap_cmp);
KSU_EXPORT_FN(ebitmap_contains);
KSU_EXPORT_FN(ebitmap_destroy);
KSU_EXPORT_FN(ebitmap_get_bit);
KSU_EXPORT_FN(ebitmap_set_bit);
KSU_EXPORT_FN(ext4_unregister_sysfs);
KSU_EXPORT_FN(fsnotify_destroy_group);
KSU_EXPORT_FN(kallsyms_lookup);
KSU_EXPORT_FN(kallsyms_lookup_name);
KSU_EXPORT_FN(kallsyms_lookup_size_offset);
KSU_EXPORT_FN(mls_compute_context_len);
KSU_EXPORT_FN(mls_context_to_sid);
KSU_EXPORT_FN(mls_sid_to_context);
KSU_EXPORT_FN(ns_get_path);
KSU_EXPORT_FN(path_mount);
KSU_EXPORT_FN(path_umount);
KSU_EXPORT_FN(policydb_context_isvalid);
KSU_EXPORT_FN(policydb_destroy);
KSU_EXPORT_FN(policydb_filenametr_search);
KSU_EXPORT_FN(policydb_load_isids);
KSU_EXPORT_FN(policydb_read);
KSU_EXPORT_FN(policydb_write);
KSU_EXPORT_FN(seccomp_filter_release);
KSU_EXPORT_FN(security_bounded_transition);
KSU_EXPORT_FN(security_inode_init_security_anon);
KSU_EXPORT_FN(selinux_status_update_policyload);
KSU_EXPORT_FN(selnl_notify_policyload);
KSU_EXPORT_FN(set_fs_pwd);
KSU_EXPORT_FN(sidtab_context_to_sid);
KSU_EXPORT_FN(sidtab_destroy);
KSU_EXPORT_FN(sidtab_search_entry);
KSU_EXPORT_FN(sidtab_sid2str_get);
KSU_EXPORT_FN(sidtab_sid2str_put);
KSU_EXPORT_FN(strncpy_from_user_nofault);
KSU_EXPORT_FN(symtab_insert);
KSU_EXPORT_FN(symtab_search);
KSU_EXPORT_FN(task_work_add);

/* data */
KSU_EXPORT_FN(__tracepoint_sys_enter);
KSU_EXPORT_FN(init_mm);
KSU_EXPORT_FN(mntns_operations);
KSU_EXPORT_FN(selinux_blob_sizes);
KSU_EXPORT_FN(selinux_state);
