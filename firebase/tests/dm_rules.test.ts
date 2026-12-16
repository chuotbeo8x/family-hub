// Test luật Firestore cho directMessages, familyMessages (khoá direct + dọn cũ của senior),
// sosAlerts, sentReminders và users/{uid}/devices.
// Chạy: `npm test` (tự bật emulator).
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  updateDoc,
  where,
  type Firestore,
} from 'firebase/firestore';
import {
  anonFor,
  clanMemberDoc,
  createRulesTestEnv,
  dbFor,
  familyMemberDoc,
  stamp,
} from './helpers.js';

let env: RulesTestEnvironment;

const db = (uid: string): Firestore => dbFor(env, uid);
const anon = (): Firestore => anonFor(env);

beforeAll(async () => {
  env = await createRulesTestEnv();
});

afterAll(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore() as unknown as Firestore;
    const at = '2026-12-01T00:00:00.000Z';

    // Nhà F1: admin (p_admin), member (p_member), senior (p_senior),
    // other (p_other), noPid (personId rỗng).
    await setDoc(doc(f, 'families/F1'), {
      name: 'Nhà 1',
      createdBy: 'admin',
      createdAt: at,
    });
    await setDoc(doc(f, 'families/F1/members/admin'), familyMemberDoc('admin', 'p_admin'));
    await setDoc(doc(f, 'families/F1/members/member'), familyMemberDoc('member', 'p_member'));
    await setDoc(doc(f, 'families/F1/members/senior'), familyMemberDoc('senior', 'p_senior'));
    await setDoc(doc(f, 'families/F1/members/other'), familyMemberDoc('member', 'p_other'));
    await setDoc(doc(f, 'families/F1/members/noPid'), familyMemberDoc('member', ''));

    // Nhà F2: stranger (p_member — thử trùng personId ở nhà khác).
    await setDoc(doc(f, 'families/F2'), {
      name: 'Nhà 2',
      createdBy: 'stranger',
      createdAt: at,
    });
    await setDoc(doc(f, 'families/F2/members/stranger'), familyMemberDoc('admin', 'p_member'));

    // Tin nhắn riêng mẫu giữa member (p_member) và senior (p_senior).
    await setDoc(doc(f, 'families/F1/directMessages/dm1'), {
      id: 'dm1',
      channel: 'direct',
      senderPersonId: 'p_member',
      senderName: 'Thành viên',
      recipientName: 'Ông Bà',
      content: 'Con biếu ông bà hộp trà',
      createdAtIso: at,
      timeLabel: 'Hôm nay, 09:00',
      isPinned: false,
      readByPersonIds: ['p_member'],
      participantIds: ['p_member', 'p_senior'],
      ...stamp(),
    });

    // Tin nhắn cũ còn nằm ở familyMessages.
    await setDoc(doc(f, 'families/F1/familyMessages/old_dm_member'), {
      id: 'old_dm_member',
      channel: 'direct',
      senderPersonId: 'p_member',
      participantIds: ['p_member', 'p_senior'],
      content: 'Tin cũ của member',
      createdAtIso: at,
      ...stamp(),
    });
    await setDoc(doc(f, 'families/F1/familyMessages/old_dm_senior'), {
      id: 'old_dm_senior',
      channel: 'direct',
      senderPersonId: 'p_senior',
      participantIds: ['p_member', 'p_senior'],
      content: 'Tin cũ của senior',
      createdAtIso: at,
      ...stamp(),
    });
    await setDoc(doc(f, 'families/F1/familyMessages/grp_member'), {
      id: 'grp_member',
      channel: 'familyChat',
      senderPersonId: 'p_member',
      content: 'Tin nhóm của member',
      createdAtIso: at,
      ...stamp(),
    });

    // Dòng họ C1 để kiểm sentReminders.
    await setDoc(doc(f, 'clans/C1'), {
      name: 'Họ 1',
      createdBy: 'clanAdmin',
      createdAt: at,
    });
    await setDoc(
      doc(f, 'clans/C1/members/clanAdmin'),
      clanMemberDoc('admin', { personId: 'p_clan_admin' }),
    );
    await setDoc(doc(f, 'families/F1/sentReminders/r1'), { sentAt: at });
    await setDoc(doc(f, 'clans/C1/sentReminders/r1'), { sentAt: at });
  });
});

describe('Quản trị không tự đổi mã hồ sơ để đọc tin riêng (Gói 3, N3)', () => {
  it('admin không đổi được personId của mình hay của người khác, nên không đọc được tin riêng', async () => {
    const a = db('admin');
    await assertFails(
      updateDoc(doc(a, 'families/F1/members/admin'), { personId: 'p_member', ...stamp() }),
    );
    await assertFails(
      updateDoc(doc(a, 'families/F1/members/other'), { personId: 'p_member', ...stamp() }),
    );
    await assertFails(
      setDoc(
        doc(a, 'families/F1/members/admin'),
        { personId: 'p_senior', ...stamp() },
        { merge: true },
      ),
    );
    // Xoá trường cũng là đổi.
    await assertFails(
      setDoc(doc(a, 'families/F1/members/other'), {
        name: 'Người khác',
        level: 'member',
        ...stamp(),
      }),
    );
    await assertFails(getDoc(doc(a, 'families/F1/directMessages/dm1')));
    // Các việc quản trị khác vẫn làm được.
    await assertSucceeds(
      updateDoc(doc(a, 'families/F1/members/other'), { level: 'senior', ...stamp() }),
    );
    await assertSucceeds(
      setDoc(
        doc(a, 'families/F1/members/other'),
        { level: 'member', personId: 'p_other', ...stamp() },
        { merge: true },
      ),
    );
  });
});

describe('Luật directMessages, familyMessages, sosAlerts, sentReminders & devices', () => {
  it('directMessages: chỉ người trong participantIds đọc và truy vấn array-contains được', async () => {
    await assertSucceeds(getDoc(doc(db('member'), 'families/F1/directMessages/dm1')));
    await assertSucceeds(getDoc(doc(db('senior'), 'families/F1/directMessages/dm1')));

    await assertSucceeds(
      getDocs(
        query(
          collection(db('member'), 'families/F1/directMessages'),
          where('participantIds', 'array-contains', 'p_member'),
        ),
      ),
    );
    await assertSucceeds(
      getDocs(
        query(
          collection(db('senior'), 'families/F1/directMessages'),
          where('participantIds', 'array-contains', 'p_senior'),
        ),
      ),
    );

    // Người khác trong nhà (kể cả admin) không được đọc hoặc truy vấn.
    await assertFails(getDoc(doc(db('other'), 'families/F1/directMessages/dm1')));
    await assertFails(getDoc(doc(db('admin'), 'families/F1/directMessages/dm1')));
    await assertFails(getDocs(collection(db('member'), 'families/F1/directMessages')));
    await assertFails(getDocs(collection(db('admin'), 'families/F1/directMessages')));
    await assertFails(
      getDocs(
        query(
          collection(db('other'), 'families/F1/directMessages'),
          where('participantIds', 'array-contains', 'p_member'),
        ),
      ),
    );
    await assertFails(
      getDocs(
        query(
          collection(db('admin'), 'families/F1/directMessages'),
          where('participantIds', 'array-contains', 'p_member'),
        ),
      ),
    );
    // personId rỗng bị chặn.
    await assertFails(
      getDocs(
        query(
          collection(db('noPid'), 'families/F1/directMessages'),
          where('participantIds', 'array-contains', ''),
        ),
      ),
    );
  });

  it('directMessages: tạo, sửa (gồm senior đánh dấu đã đọc) và xoá đúng quyền', async () => {
    const mDb = db('member');
    const sDb = db('senior');
    const oDb = db('other');

    // Tạo hợp lệ.
    await assertSucceeds(
      setDoc(doc(mDb, 'families/F1/directMessages/dm_new'), {
        id: 'dm_new',
        channel: 'direct',
        senderPersonId: 'p_member',
        participantIds: ['p_member', 'p_other'],
        content: 'Chào',
        readByPersonIds: ['p_member'],
        ...stamp(),
      }),
    );

    // Chặn giả mạo senderPersonId, sai channel, thiếu mình trong participantIds.
    await assertFails(
      setDoc(doc(mDb, 'families/F1/directMessages/dm_spoof'), {
        id: 'dm_spoof',
        channel: 'direct',
        senderPersonId: 'p_senior',
        participantIds: ['p_member', 'p_senior'],
        content: 'Giả mạo',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(mDb, 'families/F1/directMessages/dm_bad_chan'), {
        id: 'dm_bad_chan',
        channel: 'familyChat',
        senderPersonId: 'p_member',
        participantIds: ['p_member', 'p_senior'],
        content: 'Sai kênh',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(mDb, 'families/F1/directMessages/dm_not_me'), {
        id: 'dm_not_me',
        channel: 'direct',
        senderPersonId: 'p_member',
        participantIds: ['p_other', 'p_senior'],
        content: 'Không có mình',
        ...stamp(),
      }),
    );

    // Senior cập nhật readByPersonIds khi mở hội thoại -> được phép.
    await assertSucceeds(
      updateDoc(doc(sDb, 'families/F1/directMessages/dm1'), {
        readByPersonIds: ['p_member', 'p_senior'],
        ...stamp(),
      }),
    );

    // Người nhận không sửa được nội dung tin của người gửi.
    await assertFails(
      updateDoc(doc(sDb, 'families/F1/directMessages/dm1'), {
        content: 'Ông bà không nhận trà',
        ...stamp(),
      }),
    );
    // Người gửi vẫn sửa được tin của mình.
    await assertSucceeds(
      updateDoc(doc(mDb, 'families/F1/directMessages/dm1'), {
        content: 'Con biếu ông bà hộp trà sen',
        ...stamp(),
      }),
    );

    // Chặn đổi participantIds, senderPersonId hoặc người ngoài sửa.
    await assertFails(
      updateDoc(doc(sDb, 'families/F1/directMessages/dm1'), {
        participantIds: ['p_member', 'p_other', 'p_senior'],
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(sDb, 'families/F1/directMessages/dm1'), {
        senderPersonId: 'p_senior',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(oDb, 'families/F1/directMessages/dm1'), {
        readByPersonIds: ['p_other'],
        ...stamp(),
      }),
    );

    // Xoá: người khác không xoá được; người gửi xoá được; admin xoá được.
    await assertFails(deleteDoc(doc(oDb, 'families/F1/directMessages/dm1')));
    await assertSucceeds(deleteDoc(doc(mDb, 'families/F1/directMessages/dm_new')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'families/F1/directMessages/dm1')));
  });

  it('familyMessages: chặn ghi channel direct; senior chỉ xoá được DM cũ của mình', async () => {
    // Không ai được tạo mới / sửa channel == 'direct' trong familyMessages.
    for (const uid of ['admin', 'member', 'senior']) {
      await assertFails(
        setDoc(doc(db(uid), 'families/F1/familyMessages/new_dm'), {
          id: 'new_dm',
          channel: 'direct',
          senderPersonId: `p_${uid}`,
          participantIds: ['p_member', 'p_senior'],
          content: 'Lọt vào familyMessages',
          ...stamp(),
        }),
      );
    }

    // Tin nhóm bình thường vẫn ghi được (cả senior).
    await assertSucceeds(
      setDoc(doc(db('senior'), 'families/F1/familyMessages/s_group'), {
        id: 's_group',
        channel: 'seniorMailbox',
        senderPersonId: 'p_senior',
        content: 'Ông chào cả nhà',
        ...stamp(),
      }),
    );

    // Senior không xoá được DM cũ của người khác hay tin nhóm.
    await assertFails(deleteDoc(doc(db('senior'), 'families/F1/familyMessages/old_dm_member')));
    await assertFails(deleteDoc(doc(db('senior'), 'families/F1/familyMessages/grp_member')));

    // Senior xoá được DM cũ của chính mình để dọn khi chuyển sang directMessages.
    await assertSucceeds(deleteDoc(doc(db('senior'), 'families/F1/familyMessages/old_dm_senior')));

    // Member và admin vẫn xoá được bản DM cũ của nhà.
    await assertSucceeds(deleteDoc(doc(db('member'), 'families/F1/familyMessages/old_dm_member')));
  });

  it('sosAlerts: thành viên (gồm senior) tạo/đọc SOS thật; chặn giả mạo, isTest, sửa/xoá', async () => {
    await assertSucceeds(
      setDoc(doc(db('senior'), 'families/F1/sosAlerts/s1'), {
        id: 's1',
        senderUid: 'senior',
        senderName: 'Ông Nội',
        familyId: 'F1',
        isTest: false,
        createdAt: '2026-12-05T10:00:00.000Z',
        ...stamp(),
      }),
    );

    await assertSucceeds(getDoc(doc(db('member'), 'families/F1/sosAlerts/s1')));
    await assertSucceeds(getDocs(collection(db('admin'), 'families/F1/sosAlerts')));

    // Chặn người ngoài nhà.
    await assertFails(getDoc(doc(db('stranger'), 'families/F1/sosAlerts/s1')));
    await assertFails(
      setDoc(doc(db('stranger'), 'families/F1/sosAlerts/s2'), {
        id: 's2',
        senderUid: 'stranger',
        familyId: 'F1',
        isTest: false,
        ...stamp(),
      }),
    );

    // Chặn giả mạo senderUid, sai familyId, isTest: true.
    await assertFails(
      setDoc(doc(db('senior'), 'families/F1/sosAlerts/s_spoof'), {
        id: 's_spoof',
        senderUid: 'member',
        familyId: 'F1',
        isTest: false,
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('senior'), 'families/F1/sosAlerts/s_wrong_fam'), {
        id: 's_wrong_fam',
        senderUid: 'senior',
        familyId: 'F2',
        isTest: false,
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('senior'), 'families/F1/sosAlerts/s_test'), {
        id: 's_test',
        senderUid: 'senior',
        familyId: 'F1',
        isTest: true,
        ...stamp(),
      }),
    );

    // Chặn sửa/xoá kể cả admin.
    await assertFails(
      updateDoc(doc(db('admin'), 'families/F1/sosAlerts/s1'), { senderName: 'X' }),
    );
    await assertFails(deleteDoc(doc(db('admin'), 'families/F1/sosAlerts/s1')));
  });

  it('sosAlerts/acks: người trong nhà nhận "đang xử lý" cho chính mình, một lần; chặn giả mạo, người gửi, người ngoài', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, 'families/F1/sosAlerts/s_ack'), {
        id: 's_ack',
        senderUid: 'senior',
        senderName: 'Ông Nội',
        familyId: 'F1',
        isTest: false,
      });
    });
    const ack = (uid: string, name = 'Lan') => ({ uid, name, ...stamp() });
    const ackPath = (uid: string) => `families/F1/sosAlerts/s_ack/acks/${uid}`;

    // Thành viên nhận cho chính mình; cả nhà đọc được.
    await assertSucceeds(setDoc(doc(db('member'), ackPath('member')), ack('member')));
    await assertSucceeds(getDoc(doc(db('senior'), ackPath('member'))));
    await assertSucceeds(
      getDocs(collection(db('admin'), 'families/F1/sosAlerts/s_ack/acks')),
    );

    // Bấm lại (ghi đè), sửa, xoá đều bị chặn.
    await assertFails(setDoc(doc(db('member'), ackPath('member')), ack('member')));
    await assertFails(updateDoc(doc(db('member'), ackPath('member')), { name: 'X' }));
    await assertFails(deleteDoc(doc(db('member'), ackPath('member'))));

    // Nhận thay người khác (đường dẫn hoặc uid bên trong) bị chặn.
    await assertFails(setDoc(doc(db('member'), ackPath('other')), ack('other')));
    await assertFails(setDoc(doc(db('other'), ackPath('other')), ack('member')));

    // Người gửi không tự nhận SOS của mình.
    await assertFails(setDoc(doc(db('senior'), ackPath('senior')), ack('senior')));

    // Thêm trường lạ, giờ tự đặt, tên quá dài bị chặn.
    await assertFails(
      setDoc(doc(db('other'), ackPath('other')), { ...ack('other'), extra: 1 }),
    );
    await assertFails(
      setDoc(doc(db('other'), ackPath('other')), {
        uid: 'other',
        name: 'Lan',
        _by: 'device-1',
        _at: new Date('2026-12-01T00:00:00.000Z'),
      }),
    );
    await assertFails(
      setDoc(doc(db('other'), ackPath('other')), ack('other', 'x'.repeat(81))),
    );

    // SOS không có thật: không nhận được.
    await assertFails(
      setDoc(
        doc(db('other'), 'families/F1/sosAlerts/missing/acks/other'),
        ack('other'),
      ),
    );

    // Người ngoài nhà không đọc, không ghi được.
    await assertFails(getDoc(doc(db('stranger'), ackPath('member'))));
    await assertFails(setDoc(doc(db('stranger'), ackPath('stranger')), ack('stranger')));

    // Admin nhận cho chính mình được.
    await assertSucceeds(setDoc(doc(db('admin'), ackPath('admin')), ack('admin')));
  });

  it('sentReminders: chặn toàn bộ đọc/ghi từ client ở cả nhà và họ', async () => {
    await assertFails(getDoc(doc(db('admin'), 'families/F1/sentReminders/r1')));
    await assertFails(getDocs(collection(db('admin'), 'families/F1/sentReminders')));
    await assertFails(
      setDoc(doc(db('admin'), 'families/F1/sentReminders/r2'), { x: 1 }),
    );
    await assertFails(deleteDoc(doc(db('admin'), 'families/F1/sentReminders/r1')));

    await assertFails(getDoc(doc(db('clanAdmin'), 'clans/C1/sentReminders/r1')));
    await assertFails(getDocs(collection(db('clanAdmin'), 'clans/C1/sentReminders')));
    await assertFails(
      setDoc(doc(db('clanAdmin'), 'clans/C1/sentReminders/r2'), { x: 1 }),
    );
    await assertFails(deleteDoc(doc(db('clanAdmin'), 'clans/C1/sentReminders/r1')));
  });

  it('users/{uid}/devices/{deviceId}: chỉ chính chủ đọc/ghi/xoá được', async () => {
    await assertSucceeds(
      setDoc(doc(db('member'), 'users/member/devices/dev1'), {
        token: 'fcm_tok_1',
        platform: 'android',
        familyId: 'F1',
        ...stamp(),
      }),
    );
    await assertSucceeds(getDoc(doc(db('member'), 'users/member/devices/dev1')));
    await assertSucceeds(getDocs(collection(db('member'), 'users/member/devices')));
    await assertSucceeds(
      updateDoc(doc(db('member'), 'users/member/devices/dev1'), {
        token: 'fcm_tok_2',
      }),
    );

    // Người khác và chưa đăng nhập bị chặn.
    await assertFails(getDoc(doc(db('admin'), 'users/member/devices/dev1')));
    await assertFails(
      setDoc(doc(db('admin'), 'users/member/devices/dev2'), { token: 'hack' }),
    );
    await assertFails(deleteDoc(doc(db('admin'), 'users/member/devices/dev1')));
    await assertFails(getDoc(doc(anon(), 'users/member/devices/dev1')));

    // Chính chủ xoá được khi đăng xuất.
    await assertSucceeds(deleteDoc(doc(db('member'), 'users/member/devices/dev1')));
  });

  it('senior có thể tạo/trả lời directMessages; người ngoài nhà & anon bị chặn mọi đường mới', async () => {
    await assertSucceeds(
      setDoc(doc(db('senior'), 'families/F1/directMessages/dm_senior'), {
        id: 'dm_senior',
        channel: 'direct',
        senderPersonId: 'p_senior',
        participantIds: ['p_member', 'p_senior'],
        content: 'Ông trả lời con',
        readByPersonIds: ['p_senior'],
        ...stamp(),
      }),
    );

    // Người nhà F2 (dù personId trùng 'p_member') không đọc/truy vấn được F1.
    await assertFails(getDoc(doc(db('stranger'), 'families/F1/directMessages/dm1')));
    await assertFails(
      getDocs(
        query(
          collection(db('stranger'), 'families/F1/directMessages'),
          where('participantIds', 'array-contains', 'p_member'),
        ),
      ),
    );

    // Chưa đăng nhập bị chặn toàn bộ.
    await assertFails(getDoc(doc(anon(), 'families/F1/directMessages/dm1')));
    await assertFails(getDoc(doc(anon(), 'families/F1/sosAlerts/s1')));
    await assertFails(
      setDoc(doc(anon(), 'users/member/devices/dev_anon'), { token: 'x' }),
    );

    // directMessages bắt buộc _at là giờ máy chủ (thiếu hoặc giờ tương lai bị chặn).
    const future = new Date('2099-01-01T00:00:00.000Z');
    await assertFails(
      setDoc(doc(db('member'), 'families/F1/directMessages/dm_nostamp'), {
        id: 'dm_nostamp',
        channel: 'direct',
        senderPersonId: 'p_member',
        participantIds: ['p_member', 'p_senior'],
        content: 'Thiếu _at',
        readByPersonIds: ['p_member'],
      }),
    );
    await assertFails(
      updateDoc(doc(db('senior'), 'families/F1/directMessages/dm_senior'), {
        readByPersonIds: ['p_senior', 'p_member'],
        _at: future,
      }),
    );
  });
});
