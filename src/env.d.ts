declare namespace App {
  interface Locals {
    navigation?: { access: {stock:boolean;finance:boolean;warranty:boolean;reports:boolean}|null; customers:boolean; orders:boolean };
    staff?: import('./lib/server/staff').StaffMember;
    staffClient?: import('./lib/server/staff').StaffClient;
  }
}
