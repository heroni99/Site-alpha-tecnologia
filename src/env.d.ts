declare namespace App {
  interface Locals {
    staff?: import('./lib/server/staff').StaffMember;
    staffClient?: import('./lib/server/staff').StaffClient;
  }
}
