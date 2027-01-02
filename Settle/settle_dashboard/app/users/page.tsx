'use client';

import React, { useEffect, useState } from 'react';
import { Header } from '@/components/Header';
import { StatusBadge } from '@/components/StatusBadge';
import { api } from '@/lib/api';
import { UserItem } from '@/lib/types';
import { Users, UserPlus, Shield, CheckCircle, X, Edit2, Eye } from 'lucide-react';

export default function UsersPage() {
  const [users, setUsers] = useState<UserItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [roleFilter, setRoleFilter] = useState('');
  const [showModal, setShowModal] = useState(false);
  const [email, setEmail] = useState('');
  const [username, setUsername] = useState('');
  const [role, setRole] = useState('editor');
  const [password, setPassword] = useState('');
  const [saving, setSaving] = useState(false);

  // Edit User State
  const [editingUser, setEditingUser] = useState<UserItem | null>(null);
  const [editRole, setEditRole] = useState('editor');
  const [editActive, setEditActive] = useState(true);
  const [updating, setUpdating] = useState(false);
  const [viewUser, setViewUser] = useState<UserItem | null>(null);
  const [viewDetail, setViewDetail] = useState<any>(null);
  const [viewLoading, setViewLoading] = useState(false);

  const loadUsers = async () => {
    try {
      setLoading(true);
      const res = await api.getUsers(roleFilter || undefined);
      setUsers(res);
    } catch (err) {
      console.error(err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadUsers();
  }, [roleFilter]);

  const openView = async (u: UserItem) => {
    setViewUser(u); setViewDetail(null); setViewLoading(true);
    try { setViewDetail(await api.getUserDetail(u.id)); }
    catch (err) { console.error(err); }
    finally { setViewLoading(false); }
  };

  const openEditModal = (u: UserItem) => {
    setEditingUser(u);
    setEditRole(u.admin_role || 'editor');
    setEditActive(u.is_active);
  };

  const handleUpdateUser = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingUser) return;
    setUpdating(true);
    try {
      await api.updateUser(editingUser.id, {
        admin_role: editRole,
        is_active: editActive,
      });
      setEditingUser(null);
      loadUsers();
    } catch (err: any) {
      alert(err?.message || 'Failed to update user');
    } finally {
      setUpdating(false);
    }
  };

  const handleCreate = async (e: React.FormEvent) => {
    e.preventDefault();
    setSaving(true);
    try {
      await api.createUser({
        username: username || email.split('@')[0],
        email,
        admin_role: role,
        password,
      });
      setShowModal(false);
      setEmail('');
      setUsername('');
      setPassword('');
      loadUsers();
    } catch (err: any) {
      alert(err?.message || 'Failed to add staff member');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="flex-1 flex flex-col min-h-screen">
      <Header title="Users &amp; Staff Management" subtitle="Manage app users, households, and staff roles (Super Admin, Editor, Reviewer)" />

      <main className="p-6 md:p-8 space-y-6 flex-1 max-w-7xl w-full mx-auto">
        <div className="flex items-center justify-between flex-wrap gap-4">
          <div>
            <h2 className="text-xl font-bold text-[#123332] font-display">
              User Accounts &amp; Admin Staff ({users.length})
            </h2>
            <p className="text-xs text-[#5A5F6B]">
              Only staff accounts have admin dashboard access. App users log in via Apple, Google, or Email OTP.
            </p>
          </div>

          <div className="flex items-center gap-3">
            <select
              value={roleFilter}
              onChange={(e) => setRoleFilter(e.target.value)}
              className="px-3 py-2 bg-white border border-[#DEDEE2] rounded-lg text-xs font-semibold text-[#123332]"
            >
              <option value="">All Accounts</option>
              <option value="admin">Admin Staff Only</option>
              <option value="super_admin">Super Admins</option>
              <option value="editor">Editors</option>
              <option value="reviewer">Reviewers</option>
            </select>

            <button
              onClick={() => setShowModal(true)}
              className="flex items-center gap-2 px-4 py-2 bg-[#123332] hover:bg-[#1B4745] text-white rounded-lg text-xs font-semibold shadow-sm transition"
            >
              <UserPlus size={15} />
              <span>Add Admin Staff</span>
            </button>
          </div>
        </div>

        {/* Users Table */}
        <div className="bg-white rounded-2xl border border-[#DEDEE2] shadow-sm overflow-hidden">
          <table className="w-full text-left text-sm">
            <thead className="bg-[#F9FAFB] text-xs font-semibold text-[#5A5F6B] border-b uppercase">
              <tr>
                <th className="px-6 py-3.5">User Identity</th>
                <th className="px-6 py-3.5">Admin Role</th>
                <th className="px-6 py-3.5">Staff Status</th>
                <th className="px-6 py-3.5">Created Date</th>
                <th className="px-6 py-3.5">Active</th>
                <th className="px-6 py-3.5 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#F0F0F0]">
              {loading ? (
                <tr>
                  <td colSpan={6} className="px-6 py-12 text-center text-[#5A5F6B]">
                    Loading accounts...
                  </td>
                </tr>
              ) : users.length === 0 ? (
                <tr>
                  <td colSpan={6} className="px-6 py-12 text-center text-[#5A5F6B]">
                    No accounts found.
                  </td>
                </tr>
              ) : (
                users.map((u) => (
                  <tr key={u.id} className="hover:bg-[#F9FAFB] transition">
                    <td className="px-6 py-4">
                      <div className="font-semibold text-[#123332]">{u.email || u.username}</div>
                      <div className="text-xs text-[#5A5F6B] font-mono">{u.username}</div>
                    </td>
                    <td className="px-6 py-4">
                      <StatusBadge status={u.admin_role} size="sm" />
                    </td>
                    <td className="px-6 py-4 text-xs">
                      {u.is_staff ? (
                        <span className="font-semibold text-[#166534] bg-[#DCFCE7] px-2 py-0.5 rounded">
                          Staff Access
                        </span>
                      ) : (
                        <span className="text-gray-500">Mobile Client</span>
                      )}
                    </td>
                    <td className="px-6 py-4 text-xs text-[#5A5F6B]">{u.date_joined}</td>
                    <td className="px-6 py-4 text-xs font-medium text-[#166534]">
                      {u.is_active ? 'Active' : 'Paused'}
                    </td>
                    <td className="px-6 py-4 text-right">
                      <button
                        onClick={() => openView(u)}
                        className="p-1.5 text-[#5A5F6B] hover:text-[#123332] hover:bg-[#F4F4F5] rounded-md transition mr-1"
                        title="View user household & progress"
                      >
                        <Eye size={15} />
                      </button>
                      <button
                        onClick={() => openEditModal(u)}
                        className="p-1.5 text-[#5A5F6B] hover:text-[#123332] hover:bg-[#F4F4F5] rounded-md transition"
                        title="Edit user"
                      >
                        <Edit2 size={15} />
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        {viewUser && (
          <div className="fixed inset-0 z-50 bg-black/40 backdrop-blur-sm flex items-center justify-center p-4">
            <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl space-y-4 max-h-[85vh] overflow-y-auto">
              <div className="flex items-center justify-between border-b pb-3">
                <div>
                  <h3 className="font-bold text-[#123332] font-display">User Household & Progress</h3>
                  <div className="text-xs text-[#5A5F6B] mt-0.5">{viewUser.email || viewUser.username}</div>
                </div>
                <button onClick={() => setViewUser(null)} className="text-gray-400"><X size={18} /></button>
              </div>
              {viewLoading ? <div className="text-xs text-[#5A5F6B]">Loading user details…</div> :
                !viewDetail?.household ? <div className="text-xs text-[#5A5F6B]">This user has not completed onboarding/household setup yet.</div> :
                <div className="space-y-3 text-xs">
                  <div className="p-3 bg-[#F9FAFB] rounded-xl">
                    <div className="font-semibold text-[#123332] mb-1">Household</div>
                    <div>Province: {viewDetail.household.province} · City: {viewDetail.household.city || '—'} · Stage: {viewDetail.household.move_stage}</div>
                    <div className="mt-2">
                      <div className="font-semibold text-[#123332] mb-1">Members</div>
                      {(viewDetail.household.members || []).map((m: any) => (
                        <div key={m.id} className="flex justify-between border-b last:border-0 py-1">
                          <span>{m.nickname} <span className="text-[#8A8F98]">({m.role}{m.age_range ? `, ${m.age_range}` : ''})</span></span>
                        </div>
                      ))}
                    </div>
                  </div>
                  {viewDetail.plan_summary && (
                    <div className="p-3 bg-[#F9FAFB] rounded-xl">
                      <div className="font-semibold text-[#123332] mb-1">Plan progress</div>
                      <div>Tasks: {viewDetail.plan_summary.summary?.done ?? 0} / {viewDetail.plan_summary.summary?.total ?? 0} done ({viewDetail.plan_summary.summary?.percent ?? 0}%)</div>
                      <div className="mt-2 space-y-1">
                        {(viewDetail.plan_summary.members || []).map((m: any) => (
                          <div key={m.id} className="flex justify-between">
                            <span>{m.name} ({m.role})</span><span>{m.done}/{m.total} ({m.percent}%)</span>
                          </div>
                        ))}
                      </div>
                    </div>
                  )}
                </div>}
            </div>
          </div>
        )}

        {/* Edit User Modal */}
        {editingUser && (
          <div className="fixed inset-0 z-50 bg-black/40 backdrop-blur-sm flex items-center justify-center p-4">
            <div className="bg-white rounded-2xl max-w-md w-full p-6 shadow-2xl space-y-4">
              <div className="flex items-center justify-between border-b pb-3">
                <div>
                  <h3 className="font-bold text-[#123332] font-display">Edit User Permissions</h3>
                  <div className="text-xs text-[#5A5F6B] mt-0.5">{editingUser.email || editingUser.username}</div>
                </div>
                <button onClick={() => setEditingUser(null)} className="text-gray-400">
                  <X size={18} />
                </button>
              </div>

              <form onSubmit={handleUpdateUser} className="space-y-3 text-xs">
                <div>
                  <label className="block font-semibold mb-1 text-[#123332]">Admin Role</label>
                  <select
                    value={editRole}
                    onChange={(e) => setEditRole(e.target.value)}
                    className="w-full px-3 py-2 border rounded-lg focus:outline-none focus:ring-1 focus:ring-[#123332]"
                  >
                    <option value="super_admin">Super Admin (Full Access)</option>
                    <option value="editor">Editor (Content &amp; Tasks)</option>
                    <option value="reviewer">Reviewer (Audit &amp; Reports)</option>
                    <option value="">App User (No Staff Access)</option>
                  </select>
                </div>

                <div className="pt-2">
                  <label className="flex items-center gap-2 cursor-pointer">
                    <input
                      type="checkbox"
                      checked={editActive}
                      onChange={(e) => setEditActive(e.target.checked)}
                      className="rounded text-[#123332] focus:ring-[#123332]"
                    />
                    <span className="font-semibold text-[#123332]">Account is active (can sign in)</span>
                  </label>
                </div>

                <div className="pt-3 flex justify-end gap-2 border-t">
                  <button
                    type="button"
                    onClick={() => setEditingUser(null)}
                    className="px-3 py-1.5 border rounded-lg"
                  >
                    Cancel
                  </button>
                  <button
                    type="submit"
                    disabled={updating}
                    className="px-4 py-1.5 bg-[#123332] text-white rounded-lg font-medium hover:bg-[#1B4745] transition"
                  >
                    {updating ? 'Saving...' : 'Update Account'}
                  </button>
                </div>
              </form>
            </div>
          </div>
        )}

        {/* Modal */}
        {showModal && (
          <div className="fixed inset-0 z-50 bg-black/40 backdrop-blur-sm flex items-center justify-center p-4">
            <div className="bg-white rounded-2xl max-w-md w-full p-6 shadow-2xl space-y-4">
              <div className="flex items-center justify-between border-b pb-3">
                <h3 className="font-bold text-[#123332] font-display">Add Staff Member</h3>
                <button onClick={() => setShowModal(false)} className="text-gray-400">
                  <X size={18} />
                </button>
              </div>

              <form onSubmit={handleCreate} className="space-y-3 text-xs">
                <div>
                  <label className="block font-semibold mb-1">Email *</label>
                  <input
                    type="email"
                    required
                    placeholder="staff@settle.ca"
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                    className="w-full px-3 py-2 border rounded-lg"
                  />
                </div>
                <div>
                  <label className="block font-semibold mb-1">Username</label>
                  <input
                    type="text"
                    placeholder="sarah"
                    value={username}
                    onChange={(e) => setUsername(e.target.value)}
                    className="w-full px-3 py-2 border rounded-lg font-mono"
                  />
                </div>
                <div>
                  <label className="block font-semibold mb-1">Admin Role</label>
                  <select
                    value={role}
                    onChange={(e) => setRole(e.target.value)}
                    className="w-full px-3 py-2 border rounded-lg font-medium"
                  >
                    <option value="editor">Editor (Can edit/publish content)</option>
                    <option value="super_admin">Super Admin (Full access)</option>
                    <option value="reviewer">Reviewer (Audit &amp; review only)</option>
                  </select>
                </div>
                <div>
                  <label className="block font-semibold mb-1">Password</label>
                  <input
                    type="password"
                    placeholder="Min 8 characters" required minLength={8}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    className="w-full px-3 py-2 border rounded-lg font-mono"
                  />
                </div>

                <div className="pt-2 flex justify-end gap-2 border-t">
                  <button
                    type="button"
                    onClick={() => setShowModal(false)}
                    className="px-3 py-1.5 border rounded-lg"
                  >
                    Cancel
                  </button>
                  <button
                    type="submit"
                    disabled={saving}
                    className="px-4 py-1.5 bg-[#123332] text-white rounded-lg font-medium"
                  >
                    {saving ? 'Saving...' : 'Add Staff'}
                  </button>
                </div>
              </form>
            </div>
          </div>
        )}
      </main>
    </div>
  );
}
