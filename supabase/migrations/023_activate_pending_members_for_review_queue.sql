begin;
update public.profiles
set approval_status='approved',
    admin_review_pending=true
where approval_status is distinct from 'rejected'
  and approval_status is distinct from 'approved';
commit;
